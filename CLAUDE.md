# Chinni

macOS uchun tozalash ilovasi (SwiftUI, Swift 6, SwiftPM, macOS 15+). Interfeys oʻzbekcha (lotin, `ʻ` va `ʼ` belgilari bilan).
Tanishlarga tekin tarqatiladi. Nomi "chinnidek toza" iborasidan; har boʻlimning oʻz lagani va rangi bor.

## Buyruqlar
- Test: `swift test` (faqat vaqtinchalik papkada ishlaydi)
- Tayyor ilova: `scripts/build-app.sh` → `dist/Chinni.app` (`--universal`: Intel uchun ham)
- Belgi: `scripts/make-icon.sh`
- Xavfsiz sinash: `scripts/make-sandbox.sh /yoʻl`, keyin `CHINNI_SANDBOX=/yoʻl .build/debug/Chinni`

## Qoidalar
- Oʻchirishni hech qachon haqiqiy fayllarda sinama. Faqat test yoki sandbox.
- Har bir oʻchirish `Remover` → `SafetyGuard` orqali oʻtadi. Uni chetlab oʻtadigan yoʻl qoʻshma.
- Shubha boʻlsa `.review`: element oldindan belgilanmaydi. `.safe` faqat qayta tiklanadigan yoki serverda bor narsa uchun.
- Avval Savat, keyin alohida tasdiq bilan faqat Chinni koʻchirgan narsalar oʻchiriladi.

## Xarita
- `Sources/ChinniCore`: skanerlar, git, xavfsizlik, oʻchirish (UI yoʻq)
- `Sources/Chinni`: oynalar, `PlateShader` (Metal, ishga tushganda yigʻiladi), `PlateRenderer` (animatsiya)
- `docs/architecture.md`: xavfsizlik qoidalari va tuzoqlar. `docs/changelog.md`: tarix
