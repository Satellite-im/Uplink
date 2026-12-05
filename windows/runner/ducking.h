// Whether Windows lowers the app's own sounds while it is in a call (ducking.cpp): other apps follow Windows' own setting.
#ifndef RUNNER_DUCKING_H_
#define RUNNER_DUCKING_H_

#include <flutter/binary_messenger.h>

// Answers lib/voice/ducking.dart's "set" on "ghost/ducking".
void RegisterDucking(flutter::BinaryMessenger* messenger);

#endif
