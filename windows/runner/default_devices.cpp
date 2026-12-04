// Windows' own default microphone and speaker, for a call's "System default" (lib/voice/rtc.dart, RtcMedia._systemOwn):
// the `ghost/default_devices` channel. flutter_webrtc opens a sound device by its place in its list, and the first
// listed for a track that asks for none; that list is Windows' order of its devices, not Windows' choice of one. So
// "System default" opened whichever came first, and with a Bluetooth headset paired that could be the headset's
// microphone, which puts the headset in its call mode (mono, and quieter, for everything it plays) while Windows'
// default microphone was another (Matt, 2026-12-04, of Spotify in a call: "it makes the audio quieter still it's also
// lower quality").
//
// Here Windows says which it uses for talking to people (the communications role, which is WebRTC's own default on
// Windows too), else its default for everything else, by its own id for each (IMMDevice::GetId). That is the id
// flutter_webrtc lists the device by: libwebrtc's sound (AudioDeviceWindowsCore) lists Windows' working endpoints and
// gives each one's GetId, as UTF-8, which flutter_webrtc passes on unchanged.
#include "default_devices.h"

#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <windows.h>
#include <mmdeviceapi.h>
#include <wrl/client.h>

#include <memory>
#include <string>

#include "utils.h"

using Microsoft::WRL::ComPtr;

namespace {

std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> g_channel;

// Windows' id of its default device of [flow] (eCapture, eRender): the one for talking to people, else the one for
// everything else. Empty where there is none.
std::string DefaultId(IMMDeviceEnumerator* devices, EDataFlow flow) {
  for (ERole role : {eCommunications, eConsole}) {
    ComPtr<IMMDevice> device;
    if (FAILED(devices->GetDefaultAudioEndpoint(flow, role, &device)) || !device) continue;
    LPWSTR id = nullptr;
    if (FAILED(device->GetId(&id)) || id == nullptr) continue;
    std::string out = Utf8FromUtf16(id);
    CoTaskMemFree(id);
    if (!out.empty()) return out;
  }
  return std::string();
}

}  // namespace

void RegisterDefaultDevices(flutter::BinaryMessenger* messenger) {
  g_channel = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(messenger, "ghost/default_devices", &flutter::StandardMethodCodec::GetInstance());
  g_channel->SetMethodCallHandler([](const flutter::MethodCall<flutter::EncodableValue>& call, std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
    if (call.method_name() != "get") {
      result->NotImplemented();
      return;
    }
    // On the platform thread, which the runner made a single-threaded apartment (main.cpp): asked once as a call starts
    // and when its devices change, a few milliseconds.
    ComPtr<IMMDeviceEnumerator> devices;
    if (FAILED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL, IID_PPV_ARGS(&devices)))) {
      result->Error("unavailable", "Windows' sound devices could not be asked");
      return;
    }
    // A device there is none of is left out: the app then opens the first listed, as before.
    flutter::EncodableMap out;
    const std::string input = DefaultId(devices.Get(), eCapture);
    const std::string output = DefaultId(devices.Get(), eRender);
    if (!input.empty()) out[flutter::EncodableValue("input")] = flutter::EncodableValue(input);
    if (!output.empty()) out[flutter::EncodableValue("output")] = flutter::EncodableValue(output);
    result->Success(flutter::EncodableValue(out));
  });
}
