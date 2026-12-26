# Cubeam

macOS uchun tozalash ilovasi (SwiftUI, Swift 6, SwiftPM, macOS 15+, faqat M chipli Mac: Intel va Windows haqida oʻylanmaydi, M1 asos). Interfeys oʻzbekcha, 2026-yil oktabrda qabul qilingan yangi alifboda: Ö Ğ Ş Ç, tutuq belgisi `ʼ`, "ng" oʻzgarmaydi. Fayl nomi, yoʻl, buyruq va `branch` kabi atamalar oʻz holicha. Ruscha va inglizcha tarjimasi bor: yangi matn `tr("…")` ichida va `Translations.swift` da uch tilda.
Nomi hamma tilda "Cubeam" (2026-12-26 gacha "Çinni"), fayl `Cubeam.app`. Ichki nomlar eskicha: bundle id `uz.chinni.app`, dastur, papka va turlar `Chinni`, repo `chinni`. Ularni oʻzgartirma: yangilanish, ruxsatlar va saqlangan sozlamalar shunga bogʻliq (`docs/architecture.md`, "Nomi").
Tanishlarga tekin tarqatiladi. Asosiy koʻrinishi nur sochadigan kub, rangi bitta: moviy.

## Buyruqlar
- Test: `swift test` (faqat vaqtinchalik papkada ishlaydi)
- Tayyor ilova: `scripts/build-app.sh` → `dist/Cubeam.app` (faqat M chip)
- Oʻrnatish oynasi: `scripts/make-dmg.sh` (`release.sh` oʻzi chaqiradi), surati `docs/dmg`
- Belgi: `Resources/Cubeam.iconset` va `Cubeam.icon` dan `scripts/make-icon.sh` yigʻadi
- Yangi versiya: `docs/releases/<versiya>.txt` (va `.ru.txt`, `.en.txt`) yoz, `scripts/release.sh <versiya>` (tayyorlaydi), `--publish` (hammaga chiqadi, avval foydalanuvchidan soʻra)
- Xavfsiz sinash: `scripts/make-sandbox.sh /yoʻl`, keyin `CHINNI_SANDBOX=/yoʻl .build/debug/Chinni`

## Qoidalar
- Oʻchirishni hech qachon haqiqiy fayllarda sinama. Faqat test yoki sandbox.
- Har bir oʻchirish `Remover` → `SafetyGuard` orqali oʻtadi. Uni chetlab oʻtadigan yoʻl qoʻshma.
- Sinov nusxasi foydalanuvchining ekranida oldinga chiqmasin va klaviaturani olmasin: debug yigʻma oʻzi orqada turadi (`StayBehind`), release yigʻmani ochishdan oldin soʻra. Tizim sozlamalari oynasini ochma.
- Shubha boʻlsa `.review`: element oldindan belgilanmaydi. `.safe` faqat qayta tiklanadigan yoki serverda bor narsa uchun.
- Avval Savat, keyin alohida tasdiq bilan faqat ilovaning oʻzi koʻchirgan narsalar oʻchiriladi.
- Kundalik boʻlimlarda "keş", "jurnal", "worktree" yozilmaydi: "vaqtinça fayl", "iş yozuvi", "loyiha nusxasi". Dasturçi boʻlimlarida keş mumkin.

## Xarita
- `Sources/ChinniCore`: skanerlar, git, xavfsizlik, oʻchirish (UI yoʻq)
- `Sources/Chinni/AppModel.swift`: `Section` (ekranlar), menyu qatorlari, tekshirish va tozalash yoʻli
- `Sources/Chinni`: oynalar. `Pieces.swift`: bir necha sahifada ishlatiladigan boʻlaklar
- `Sources/Chinni/Cube`: butun oyna bitta nurli kub atrofida. `CubePage`, `CubeRoom` qaysi sahifa va kub qayerda; `CubeFigures` raqamlar, `CubeBody` harakat, `CubeRenderer` chizish, `CubeHome` bosh sahifa; `Inside*` boʻlim ichi (sabablar `ChinniCore/Reasons.swift` da); `DaysBody` disk tarixi ustunlari; `CubeWork` tozalash bosqichlari. Kub ustidagi matnga `CubeInk`
- `Sources/Chinni/Fonts.swift`: yozuv oʻlchamlari va kulranglar. Matnga `.font(.ui(.body))`, sarlavha va katta raqamga `.display(.large)` (`.font` ichida emas), kulrang matnga `.soft` (`.secondary` emas), bosiladigan soʻzga `.buttonStyle(.words)`; `.system` faqat SF Symbol uchun
- `Sources/ChinniCore/Language.swift`, `Translations.swift`: tillar. `Sources/Chinni/LanguageChoice.swift`: qaysi tilda ochilishi
- `Sources/Chinni/Welcome.swift`, `SettingsView.swift`, `KeyWalk.swift`: birinchi ochilish, sozlamalar oynasi, klaviatura bilan yurish
- `Sources/ChinniCore/SmartSearch.swift`: gapni tushunish va qidirish. `Sources/Chinni/Search.swift`: qidiruv oynasi
- `Sources/ChinniCore/DiskMap.swift`, `Sources/Chinni/MapModel.swift`: disk xaritasi (oʻlchash, qavatlar)
- `Sources/ChinniCore/History`, `Sources/Chinni/History`: disk tarixi (kim, qaysi kuni, qancha joy olgani; bashorat; kun ustunlari)
- `Sources/ChinniCore/CopyScanner.swift`, `Sources/Chinni/Copies.swift`: bir xil fayllar (topish, oʻchirishdan oldingi tekshiruv, rasmli roʻyxat)
- `Sources/ChinniCore/Vitals`, `Sources/Chinni/Bar`: menyu qatoridagi panel (oʻlchash, har soniyani yozib borish va orqaga qarash, sabab topish, panel: bitta gap, bitta kub, bitta tugma)
- `Sources/ChinniCore/Assistant`, `Sources/Chinni/Assistant*.swift`: AI yordamchi (soʻrov, nima yuborilishi, rejani tekshirish, oyna). Kalitsiz sinash: `scripts/pretend-ai.py`
- `Sources/ChinniCore/PileWatch.swift`, `Sources/Chinni/Watch.swift`: worktreeʼlar haqida ogohlantirish
- `Sources/ChinniCore/AgentScanner.swift`: AI agentlar qoldigʻi (kesh, suhbat, vaqtinchalik fayl, model)
- `Sources/ChinniCore/Freezer`, `Sources/Chinni/Freezer`: muzlatgich (eski loyihani siqish, solishtirish, qaytarish; ayoz, muz kartalari)
- `Sources/ChinniCore/DeveloperScanner.swift`, `DeveloperTools.swift`: dasturchi axlati, simctl va docker bilan ishlash
- `Sources/ChinniCore/Music.swift`, `Sources/Chinni/Music.swift`: musiqa (qaysi payt qaysi qismi, chalish, oʻchirish tugmasi)
- `Sources/ChinniCore/Feedback.swift`, `Sources/Chinni/FeedbackSheet.swift`, `bot/`: fikr bildirish (xabar, oyna, Telegram bot)
- `Sources/Chinni/Updates.swift`: yangilanish xabari va oynasi (Sparkle)
- `docs/architecture.md`: xavfsizlik qoidalari va tuzoqlar. `docs/changelog.md`: tarix
