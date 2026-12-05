// Whether Windows turns this app's own sounds down while it is in a call (Matt, 2026-11-21: "When on windows in a call
// it's making my background audio on my PC quieter is this a setting we can turn off?"). While a call talks through the
// communications device, Windows turns every other sound down by a setting of its own (Sound › Communications, "Reduce
// the volume of other sounds by 80%" unless changed there). Microsoft gives an app one way out,
// IAudioSessionControl2::SetDuckingPreference, and it is for the app that would be turned down, on its own sessions
// ("Disabling the Default Ducking Experience"): a call app cannot spare another app with it. So what is said here keeps
// this app's own sounds as loud as they were (the music played beside the call, its sounds), or leaves Windows to turn
// them down with the rest. Spotify, games and videos follow Windows' setting whatever is said here; Settings › Voice
// and video opens that setting (lib/voice/ducking.dart, openWindowsSettings).
//
// It is said, or unsaid, for this app's default session on every working microphone and speaker, which is the one
// libwebrtc's sound uses; lib/voice/ducking.dart says which before each call opens the microphone, and again after.
// GMFB-117 (tintin: "When I join the voice chat I can barely hear my spotify") had it said also for every other session
// of this app's, as each is made, and again for all of them when a device comes, goes or becomes the default one (a
// headset put on during a call), from a thread of its own that Windows tells of both. That reaches every sound of this
// app's; it could not reach Spotify's, and no call app's opt-out can (the 2026-12-04 deep dive).
#include "ducking.h"

#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <windows.h>
#include <audiopolicy.h>
#include <mmdeviceapi.h>
#include <wrl/client.h>

#include <atomic>
#include <memory>
#include <mutex>
#include <thread>
#include <vector>

using Microsoft::WRL::ComPtr;

namespace {

std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> g_channel;
// What was last said: this app's own sounds left alone (true), or Windows left to lower them.
std::atomic<bool> g_optOut{true};
std::mutex g_lock;
// Set when a device changes: the watching thread says it all again.
HANDLE g_again = nullptr;

// Says [optOut] for [control]; where [onlyOurs], only if the session is this process's own.
bool Prefer(IAudioSessionControl* control, bool optOut, bool onlyOurs) {
  ComPtr<IAudioSessionControl2> control2;
  if (FAILED(control->QueryInterface(IID_PPV_ARGS(&control2)))) return false;
  if (onlyOurs) {
    DWORD pid = 0;
    if (control2->GetProcessId(&pid) != S_OK || pid != GetCurrentProcessId()) return false;
  }
  return SUCCEEDED(control2->SetDuckingPreference(optOut ? TRUE : FALSE));
}

// [optOut] true: this app's own sounds are left alone. Returns how many sessions took it.
int SetDucking(bool optOut) {
  std::lock_guard<std::mutex> hold(g_lock);
  ComPtr<IMMDeviceEnumerator> devices;
  if (FAILED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL, IID_PPV_ARGS(&devices)))) return 0;
  ComPtr<IMMDeviceCollection> all;
  if (FAILED(devices->EnumAudioEndpoints(eAll, DEVICE_STATE_ACTIVE, &all))) return 0;
  UINT count = 0;
  all->GetCount(&count);
  int done = 0;
  for (UINT i = 0; i < count; i++) {
    ComPtr<IMMDevice> device;
    if (FAILED(all->Item(i, &device))) continue;
    ComPtr<IAudioSessionManager2> sessions;
    if (FAILED(device->Activate(__uuidof(IAudioSessionManager2), CLSCTX_ALL, nullptr, reinterpret_cast<void**>(sessions.GetAddressOf())))) continue;
    // GUID_NULL with no flags: this process's default session on the device, made if it is not there yet.
    ComPtr<IAudioSessionControl> control;
    if (SUCCEEDED(sessions->GetAudioSessionControl(&GUID_NULL, 0, &control)) && Prefer(control.Get(), optOut, false)) done++;
    // And any other session of this app's on it.
    ComPtr<IAudioSessionEnumerator> each;
    if (FAILED(sessions->GetSessionEnumerator(&each))) continue;
    int n = 0;
    each->GetCount(&n);
    for (int k = 0; k < n; k++) {
      ComPtr<IAudioSessionControl> session;
      if (SUCCEEDED(each->GetSession(k, &session)) && Prefer(session.Get(), optOut, true)) done++;
    }
  }
  return done;
}

// Told of each session made on a device: this app's own is told at once.
class SessionsWatch : public IAudioSessionNotification {
 public:
  ULONG STDMETHODCALLTYPE AddRef() override { return InterlockedIncrement(&refs_); }
  ULONG STDMETHODCALLTYPE Release() override {
    const ULONG n = InterlockedDecrement(&refs_);
    if (n == 0) delete this;
    return n;
  }
  HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid, void** out) override {
    if (iid == __uuidof(IUnknown) || iid == __uuidof(IAudioSessionNotification)) {
      *out = static_cast<IAudioSessionNotification*>(this);
      AddRef();
      return S_OK;
    }
    *out = nullptr;
    return E_NOINTERFACE;
  }
  HRESULT STDMETHODCALLTYPE OnSessionCreated(IAudioSessionControl* session) override {
    if (session != nullptr) Prefer(session, g_optOut.load(), true);
    return S_OK;
  }

 private:
  virtual ~SessionsWatch() = default;
  LONG refs_ = 1;
};

// Told when a device comes, goes or becomes the default: the watching thread goes over them all again.
class DevicesWatch : public IMMNotificationClient {
 public:
  ULONG STDMETHODCALLTYPE AddRef() override { return InterlockedIncrement(&refs_); }
  ULONG STDMETHODCALLTYPE Release() override {
    const ULONG n = InterlockedDecrement(&refs_);
    if (n == 0) delete this;
    return n;
  }
  HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid, void** out) override {
    if (iid == __uuidof(IUnknown) || iid == __uuidof(IMMNotificationClient)) {
      *out = static_cast<IMMNotificationClient*>(this);
      AddRef();
      return S_OK;
    }
    *out = nullptr;
    return E_NOINTERFACE;
  }
  HRESULT STDMETHODCALLTYPE OnDeviceStateChanged(LPCWSTR, DWORD) override { return Again(); }
  HRESULT STDMETHODCALLTYPE OnDeviceAdded(LPCWSTR) override { return Again(); }
  HRESULT STDMETHODCALLTYPE OnDeviceRemoved(LPCWSTR) override { return Again(); }
  HRESULT STDMETHODCALLTYPE OnDefaultDeviceChanged(EDataFlow, ERole, LPCWSTR) override { return Again(); }
  HRESULT STDMETHODCALLTYPE OnPropertyValueChanged(LPCWSTR, const PROPERTYKEY) override { return S_OK; }

 private:
  virtual ~DevicesWatch() = default;
  static HRESULT Again() {
    if (g_again != nullptr) SetEvent(g_again);
    return S_OK;
  }
  LONG refs_ = 1;
};

// A device's sessions being watched.
struct Watched {
  ComPtr<IAudioSessionManager2> sessions;
  ComPtr<IAudioSessionNotification> watch;
  ComPtr<IAudioSessionEnumerator> each;
};

// The watching thread, for the app's life: Windows tells of sessions only on a thread in the multithreaded apartment.
void Watch() {
  if (FAILED(CoInitializeEx(nullptr, COINIT_MULTITHREADED))) return;
  ComPtr<IMMDeviceEnumerator> devices;
  if (FAILED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL, IID_PPV_ARGS(&devices)))) {
    CoUninitialize();
    return;
  }
  ComPtr<IMMNotificationClient> client;
  client.Attach(new DevicesWatch());
  devices->RegisterEndpointNotificationCallback(client.Get());
  std::vector<Watched> watched;
  for (;;) {
    for (auto& w : watched) w.sessions->UnregisterSessionNotification(w.watch.Get());
    watched.clear();
    ComPtr<IMMDeviceCollection> all;
    if (SUCCEEDED(devices->EnumAudioEndpoints(eAll, DEVICE_STATE_ACTIVE, &all))) {
      UINT count = 0;
      all->GetCount(&count);
      for (UINT i = 0; i < count; i++) {
        ComPtr<IMMDevice> device;
        if (FAILED(all->Item(i, &device))) continue;
        Watched w;
        if (FAILED(device->Activate(__uuidof(IAudioSessionManager2), CLSCTX_ALL, nullptr, reinterpret_cast<void**>(w.sessions.GetAddressOf())))) continue;
        w.watch.Attach(new SessionsWatch());
        if (FAILED(w.sessions->RegisterSessionNotification(w.watch.Get()))) continue;
        // Windows starts telling of a device's sessions once they have been listed.
        w.sessions->GetSessionEnumerator(&w.each);
        watched.push_back(std::move(w));
      }
    }
    SetDucking(g_optOut.load());
    WaitForSingleObject(g_again, INFINITE);
    // A device coming usually brings several changes at once: taken together.
    Sleep(300);
    ResetEvent(g_again);
  }
}

}  // namespace

void RegisterDucking(flutter::BinaryMessenger* messenger) {
  // This app's own sounds left alone from the start, as the app's choice is unless changed; the app says again before
  // a call.
  SetDucking(true);
  g_again = CreateEventW(nullptr, FALSE, FALSE, nullptr);
  if (g_again != nullptr) std::thread(Watch).detach();
  g_channel = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(messenger, "ghost/ducking", &flutter::StandardMethodCodec::GetInstance());
  g_channel->SetMethodCallHandler([](const flutter::MethodCall<flutter::EncodableValue>& call, std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
    if (call.method_name() == "set") {
      bool optOut = true;
      if (const auto* args = std::get_if<flutter::EncodableMap>(call.arguments())) {
        auto o = args->find(flutter::EncodableValue("leaveOthers"));
        if (o != args->end()) {
          if (const auto* v = std::get_if<bool>(&o->second)) optOut = *v;
        }
      }
      g_optOut = optOut;
      result->Success(flutter::EncodableValue(SetDucking(optOut)));
      return;
    }
    result->NotImplemented();
  });
}
