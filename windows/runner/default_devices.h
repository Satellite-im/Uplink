// Windows' own default microphone and speaker, which a call's "System default" opens (default_devices.cpp).
#ifndef RUNNER_DEFAULT_DEVICES_H_
#define RUNNER_DEFAULT_DEVICES_H_

#include <flutter/binary_messenger.h>

// Answers lib/voice/rtc.dart's "get" on "ghost/default_devices" (SoundDevices.defaults).
void RegisterDefaultDevices(flutter::BinaryMessenger* messenger);

#endif
