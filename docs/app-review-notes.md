# App Review Notes (paste into App Store Connect > App Review Information > Notes)

## 1. Screen recording
Attached to this submission: ScreenRecording_12-05-2026 09-36-17_1 (4).mp4 (App Review Information > Attachment).
(Recorded on a physical iPhone running the latest iOS, starting from app launch.)
Flow shown: launch -> Choose Photo -> contact sheet of 14 film looks -> tap a look -> compare with original
-> adjust / crop -> Save to Photos (add-only permission prompt) -> Share sheet -> share a photo to FilmBoard
from the Photos app via the Share Extension.
The app has no account, login, user-generated content, social features or in-app purchases,
so none of those flows exist.

## 2. Purpose and target audience
FilmBoard shows one of the user's own photos in 14 film-style looks (Standard, Vivid, Soft, Documentary,
Retro Negative, Warm Album, Golden Negative, Cinema, Faded Print, Bleach Bypass, Fine Mono, Mono, Hard Mono,
Sepia) side by side with the original. Choosing a look by comparing all of them at once is slow in other
editors. Users can then adjust the look, crop, and save or share the result.
Audience: casual and hobbyist photographers who like the film aesthetic.

## 3. How to use the main features (no login, no credentials)
1. Open the app and tap "Choose Photo" (system photo picker; no library permission needed to pick).
   Any photo from the device library works. Alternatively, in Photos tap Share -> FilmBoard.
2. The contact sheet shows all 14 looks. Pinch to change grid size; tap a look to open it.
3. Compare with the original, adjust, and crop.
4. Save to Photos (add-only permission) or use the Share button.
Only a photo from the device is needed; no sample files or server are required.

## 4. External services
None. All processing runs on device with Apple's Core Image. No network access, analytics, ads,
authentication, payment or AI services. Photos never leave the device. Only look settings and grid size
are stored locally in UserDefaults. Apple frameworks used: SwiftUI, PhotosUI, Photos, Core Image.

## 5. Regional differences
None. The app works identically in all regions. UI language follows the device language.

## 6. Regulated industry / protected material
Not applicable. The film look names are the app's own, and no third-party brands, logos or protected
material are used.
