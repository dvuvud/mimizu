#import "HotKeys.h"

#import <AppKit/AppKit.h>
#import <Carbon/Carbon.h>

#include "Config.h"

namespace {

constexpr int kSlots = 3;
EventHotKeyRef gRefs[kSlots];
std::function<void()> gActions[kSlots];
EventHandlerRef gHandler = nullptr;

OSStatus onHotKey(EventHandlerCallRef, EventRef event, void *) {
  EventHotKeyID hk;
  GetEventParameter(event, kEventParamDirectObject, typeEventHotKeyID, nullptr, sizeof(hk),
                    nullptr, &hk);
  if (hk.id < kSlots && gActions[hk.id]) {
    std::function<void()> action = gActions[hk.id];
    dispatch_async(dispatch_get_main_queue(), ^{ action(); });
  }
  return noErr;
}

} // namespace

void HotKeys::set(int slot, const Hotkey &hotkey, std::function<void()> action) {
  if (!gHandler) {
    EventTypeSpec spec = {kEventClassKeyboard, kEventHotKeyPressed};
    InstallApplicationEventHandler(&onHotKey, 1, &spec, nullptr, &gHandler);
  }
  if (gRefs[slot]) {
    UnregisterEventHotKey(gRefs[slot]);
    gRefs[slot] = nullptr;
  }
  gActions[slot] = std::move(action);

  UInt32 mods = 0;
  if (hotkey.modifierMask & config::kModifierFlagCommand) mods |= cmdKey;
  if (hotkey.modifierMask & config::kModifierFlagShift) mods |= shiftKey;
  if (hotkey.modifierMask & config::kModifierFlagOption) mods |= optionKey;
  if (hotkey.modifierMask & config::kModifierFlagControl) mods |= controlKey;

  EventHotKeyID hk = {'MMZU', static_cast<UInt32>(slot)};
  OSStatus status = RegisterEventHotKey(hotkey.keyCode, mods, hk, GetApplicationEventTarget(), 0,
                                        &gRefs[slot]);
  if (status != noErr) NSLog(@"[Mimizu] Could not register hotkey %d (error %d)", slot, (int)status);
}
