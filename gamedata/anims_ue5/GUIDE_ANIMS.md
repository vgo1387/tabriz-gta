# انیمیشن‌های UE5 Mannequin (۱۵۰ کلیپ، لایسنس MIT)

منبع: https://github.com/ghostpix221/Motion-Library (کلیپ اینستاگرام: https://www.instagram.com/reel/DhfXp8FMmeO/ از jaklstudios)

ساخته‌شده با Cascadeur + AI. هر FBX فقط اسکلت و حرکت دارد؛ مش، متریال، تکسچر و پروپ ندارد.

- اسکلت: UE5 Mannequin (SK_Mannequin)، root + ۸۸ استخوان
- نرخ فریم: ۳۰ fps
- نسخه هدف آنریل: 5.9

## پوشه‌ها
- `RootMotion/` هر ۱۵۰ کلیپ؛ حرکت روی استخوان root است.
- `InPlace/` ۱۰۳ نسخه بدون حرکت افقی root (برای بازی و گودو مناسب‌تر).
- `MANIFEST_150.csv` نام، دسته، پرامپت، طول، مسافت حرکت و فایل هر کلیپ.
- `LICENSE.txt` لایسنس MIT
- `SHA256SUMS.txt` چک‌سام

## دسته‌ها (150 کلیپ)

- Locomotion: 25
- Sports: 25
- Combat: 25
- Daily Tasks: 25
- Gestures: 20
- Acrobatics: 15
- Dance: 15

## وارد کردن در آنریل ۵.۹
۱. زیپ را باز کن. ۲. SK_Mannequin را در پروژه داشته باش (قالب Third Person دارد). ۳. فایل‌های FBX را بکش داخل Content Browser. ۴. در پنجره Import اسکلت SK_Mannequin را انتخاب کن. ۵. Import.

## نکته برای گودو
FBX را با Godot 4 ایمپورت کن؛ برای حرکت در جا از InPlace استفاده کن.