# Chinni

macOS uchun tozalash ilovasi (SwiftUI, Swift 6, SwiftPM, macOS 15+, faqat M chipli Mac: Intel va Windows haqida oʻylanmaydi, M1 asos). Interfeys oʻzbekcha, 2026-yil oktabrda qabul qilingan yangi alifboda: Ö Ğ Ş Ç, tutuq belgisi `ʼ`, "ng" oʻzgarmaydi. Fayl nomi, yoʻl, buyruq va `branch` kabi atamalar oʻz holicha. Ruscha va inglizcha tarjimasi bor: yangi matn `tr("…")` ichida va `Translations.swift` da uch tilda.
Ekranda nomi "Çinni", fayl, bundle id va repo nomi `Chinni`.
Tanishlarga tekin tarqatiladi. Nomi "chinnidek toza" iborasidan; har boʻlimning oʻz lagani bor, rangi bitta: chinni moviysi (faqat Macʼning oʻz lagani rangli).

## Buyruqlar
- Test: `swift test` (faqat vaqtinchalik papkada ishlaydi)
- Tayyor ilova: `scripts/build-app.sh` → `dist/Chinni.app` (faqat M chip)
- Belgi: `scripts/make-icon.sh`
- Yangi versiya: `docs/releases/<versiya>.txt` (va `.ru.txt`, `.en.txt`) yoz, `scripts/release.sh <versiya>` (tayyorlaydi), `--publish` (hammaga chiqadi, avval foydalanuvchidan soʻra)
- Xavfsiz sinash: `scripts/make-sandbox.sh /yoʻl`, keyin `CHINNI_SANDBOX=/yoʻl .build/debug/Chinni`

## Qoidalar
- Oʻchirishni hech qachon haqiqiy fayllarda sinama. Faqat test yoki sandbox.
- Har bir oʻchirish `Remover` → `SafetyGuard` orqali oʻtadi. Uni chetlab oʻtadigan yoʻl qoʻshma.
- Sinov nusxasi foydalanuvchining ekranida oldinga chiqmasin va klaviaturani olmasin: debug yigʻma oʻzi orqada turadi (`StayBehind`), release yigʻmani ochishdan oldin soʻra. Tizim sozlamalari oynasini ochma.
- Shubha boʻlsa `.review`: element oldindan belgilanmaydi. `.safe` faqat qayta tiklanadigan yoki serverda bor narsa uchun.
- Avval Savat, keyin alohida tasdiq bilan faqat Chinni koʻchirgan narsalar oʻchiriladi.
- Kundalik boʻlimlarda "keş", "jurnal", "worktree" yozilmaydi: "vaqtinça fayl", "iş yozuvi", "loyiha nusxasi". Dasturçi boʻlimlarida keş mumkin.

## Xarita
- `Sources/ChinniCore`: skanerlar, git, xavfsizlik, oʻchirish (UI yoʻq)
- `Sources/Chinni/AppModel.swift`: `Section` (ekranlar), yon menyu qatorlari, "Dasturçilar uçun" qaçon çiqişi
- `Sources/Chinni`: oynalar, `PlateShader` (Metal, ishga tushganda yigʻiladi), `PlateRenderer` (animatsiya)
- `Sources/Chinni/Cube`: "Umumiy" sahifasidagi nurli kub (`CubeFigures` raqamlar, `CubeBody` harakat, `CubeRenderer` chizish, `CubeHome` yozuv va tugmalar) va ichki sahifalar (`CubeRoom`, `InsideModel`, `InsideBody`, `InsideView`, `InsideList`; sabablar `ChinniCore/Reasons.swift` da). Kub ustidagi matnga `CubeInk`
- `Sources/Chinni/Fonts.swift`: yozuv oʻlchamlari va kulranglar. Matnga `.font(.ui(.body))`, sarlavha va katta raqamga `.display(.large)` (`.font` ichida emas), kulrang matnga `.soft` (`.secondary` emas), bosiladigan soʻzga `.buttonStyle(.words)`; `.system` faqat SF Symbol uchun
- `Sources/ChinniCore/Language.swift`, `Translations.swift`: tillar. `Sources/Chinni/LanguageChoice.swift`: qaysi tilda ochilishi
- `Sources/ChinniCore/Naqsh.swift`, `PlateLife.swift`, `Sources/Chinni/Plate`: har Macʼning oʻz lagani (naqsh, gullash va chang, chizish, sahifasi, ulashish). Naqsh tanlovlari tartibini oʻzgartirma
- `Sources/Chinni/Welcome.swift`, `SettingsView.swift`, `KeyWalk.swift`: birinchi ochilish, sozlamalar oynasi, klaviatura bilan yurish
- `Sources/ChinniCore/SmartSearch.swift`: gapni tushunish va qidirish. `Sources/Chinni/Search.swift`: qidiruv oynasi
- `Sources/ChinniCore/DiskMap.swift`, `Sources/Chinni/MapModel.swift`: disk xaritasi (oʻlchash, qavatlar)
- `Sources/ChinniCore/History`, `Sources/Chinni/History`: disk tarixi (kim, qaysi kuni, qancha joy olgani; bashorat; tasma)
- `Sources/ChinniCore/CopyScanner.swift`, `Sources/Chinni/Copies.swift`: bir xil fayllar (topish, oʻchirishdan oldingi tekshiruv, rasmli roʻyxat)
- `Sources/ChinniCore/Vitals`, `Sources/Chinni/Bar`: menyu qatoridagi panel (oʻlchash, har soniyani yozib borish va orqaga qarash, sabab topish, panel: bitta gap, bitta kub, bitta tugma)
- `Sources/ChinniCore/Assistant`, `Sources/Chinni/Assistant*.swift`: AI yordamchi (soʻrov, nima yuborilishi, rejani tekshirish, oyna). Kalitsiz sinash: `scripts/pretend-ai.py`
- `Sources/ChinniCore/PileWatch.swift`, `Sources/Chinni/Watch.swift`: worktreeʼlar haqida ogohlantirish
- `Sources/ChinniCore/AgentScanner.swift`: AI agentlar qoldigʻi (kesh, suhbat, vaqtinchalik fayl, model)
- `Sources/ChinniCore/Freezer`, `Sources/Chinni/Freezer`: muzlatgich (eski loyihani siqish, solishtirish, qaytarish; ayoz, muz kartalari)
- `Sources/ChinniCore/DeveloperScanner.swift`, `DeveloperTools.swift`: dasturchi axlati, simctl va docker bilan ishlash
- `Sources/ChinniCore/Feedback.swift`, `Sources/Chinni/FeedbackSheet.swift`, `bot/`: fikr bildirish (xabar, oyna, Telegram bot)
- `Sources/Chinni/Updates.swift`: yangilanish xabari va oynasi (Sparkle)
- `docs/architecture.md`: xavfsizlik qoidalari va tuzoqlar. `docs/changelog.md`: tarix
