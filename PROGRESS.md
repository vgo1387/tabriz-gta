# پیشرفت پروژه: جاده تبریز تا ورزقان

## وضعیت: فاز ۱ کامل — شهر واقع‌گرا با مدل‌های Mint + Vinish + بافت‌های Poly Haven

### کارهای انجام‌شده
1. **دانلود مدل‌های واقعی**: ۱۹ Mint (CC0) + ۱۲ Vinish (CC BY 4.0) در assets/buildings/real/
2. **بافت‌های PBR**: ۱۵ بافت Poly Haven (Grass004، Asphalt026C و...) در assets/textures/polyhaven/
3. **ادغام در city.gd**: _build_building اکنون مدل‌های واقعی را بر اساس ارتفاع/نوع انتخاب می‌کند، مقیاس به ارتفاع OSM، چرخش به بلندترین ضلع، tint و scale variation ۰٫۸۵–۱٫۳۰، fallback به رویه‌مرسی
4. **ائل‌گلی**: در landmarks.gd، دریاچه هشت‌ضلعی + کوشک + گذرگاه در ۳۸٫۰۴۶، ۴۶٫۳۲۷
5. **افزونه‌ها**: gevp، active_ragdoll، shaker، proton_scatter، TrailRenderer نصب شدند؛ ۳ مورد دارای plugin.cfg فعال شدند
6. **بافت زمین/آسفالت**: Grass004 روی زمین، Asphalt026C روی جاده‌ها (triplanar)
7. **تست headless**: ۰ SCRIPT ERROR، exit 0 — ۳۹۶۷ ساختمان، ۲۰۵۵۷ جاده

### پیش‌نمایش‌ها (GitHub)
- Street view 320px: https://raw.githubusercontent.com/vgo1387/tabriz-gta/main/previews/preview_320.jpg
- Street view 160px: https://raw.githubusercontent.com/vgo1387/tabriz-gta/main/previews/street_view_160.jpg
- Aerial view 160px: https://raw.githubusercontent.com/vgo1387/tabriz-gta/main/previews/aerial_view_160.jpg
- Closeup buildings 160px: https://raw.githubusercontent.com/vgo1387/tabriz-gta/main/previews/closeup_buildings_160.jpg

### اعتبارها
- Mint: CC0 (بدون اعتبار)
- Vinish.Dev: "Apartment Buildings" by vinish.dev, CC BY 4.0 (اعتبار الزامی)
- Poly Haven: CC0

### کارهای باقی‌مانده (فاز ۲)
- اعمال بافت Poly Haven روی پیاده‌روها
- افزایش تعداد/تنوع props (چراغ‌های شب، ترافیک، عابرها، ماشین‌های پارک‌شده)
- فعال‌سازی gevp و TrailRenderer (بدون plugin.cfg)
- آپلود تصاویر پیش‌نمایش با کیفیت بالاتر

### پیش‌نمایش‌های فاز ۲ (۱۰۲۴px، GitHub raw)
- Street view (سطح راننده): https://raw.githubusercontent.com/vgo1387/tabriz-gta/main/previews/street_view.png
- Aerial view (هوایی): https://raw.githubusercontent.com/vgo1387/tabriz-gta/main/previews/aerial_view.png
- Close-up buildings (نزدیک ساختمان‌ها و ماشین‌های پارک‌شده): https://raw.githubusercontent.com/vgo1387/tabriz-gta/main/previews/closeup_buildings.png

### وضعیت gevp / TrailRenderer
- gevp: افزونه بدون plugin.cfg است (کنترلر VehicleBody3D مبتنی بر اسکریپت). خودروی بازی با VehicleBody3D و vehicle.gd معادل آن را پیاده‌سازی می‌کند؛ فعال‌سازی gevp نیاز به جایگزینی کامل کنترلر و بازسازی صحنه دارد و ریسک regression بالا. فعلاً فعال نشد.
- TrailRenderer: دارای اسکریپت‌های C# است و به .NET نیاز دارد؛ .NET روی محیط نصب نیست. فعال نشد. به جای آن از skid_marks.gd سفارشی استفاده می‌شود.
- TrailRenderer نیاز به .NET (نصب نشده)؛ gevp نیاز به جایگزینی vehicle controller (ریسک بالا).

### تست headless
- `godot --headless --path . --quit-after 20` → exit 0، ۰ SCRIPT ERROR (فقط RID leak معمول dummy renderer).
