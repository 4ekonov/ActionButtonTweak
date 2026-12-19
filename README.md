# ActionButton (iOS 15-18)
Build: rootless only (Dopamine, palera1n rootless). `make package`, or push to GitHub and use the Actions workflow.

## Check on your device (untested - private APIs change between iOS versions)
1. sb/Tweak.xm hooks `-[SBRingerControl setRingerMuted:]`. On some iOS 16-18 builds the selector has extra args.
   Dump SpringBoard (class-dump / FLEX / `frida-trace -m "-[SBRingerControl *]"`), flip the switch,
   see which method fires and change the %hook signature.
2. Focus uses DNDModeAssertionService (private, may need adjusting).
3. Row is inserted after identifier CONTROL_CENTER (fallback GENERAL) in Settings.
4. To swap "up"/"down" meaning, edit ABTriggerOnMuted() in ABShared.h.

## Debug log
SpringBoard part writes /var/mobile/Library/Preferences/actionbtn.log (open with Filza).
Flip the switch a few times with e.g. Flashlight selected and send the file content.
