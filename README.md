# Chinni

Mac uchun bepul tozalash ilovasi. Changni artadi, chinni qoladi.

![Bosh oyna](docs/img/bosh.jpg)

- **Claude worktreeʼlari**: saqlanmagan yoki serverga yuborilmagan ishi borlari alohida koʻrsatiladi va oldindan belgilanmaydi.
- **Keraksiz fayllar**: ilovalar keshi, jurnallar, dasturlash vositalari keshi.
- **Katta fayllar**: 100 MB dan kattalari, uzoq ochilmaganlari alohida.
- **Ilovalar**: qoldiqlari bilan birga oʻchirish.
- **Aqlli qidiruv**: "1 GB dan katta eski videolar" yoki "bir oydan beri ochilmagan worktreeʼlar" deb yozish kifoya. Fayl nomlari Macʼdan tashqariga chiqmaydi.

Hammasi avval Savatga koʻchadi. Butunlay oʻchirish uchun alohida tasdiq soʻraladi.

![Supurish](docs/img/supurish.jpg)

## Yigʻish

macOS 15+ kerak. Xcode 27.3 da yigʻilgan va sinalgan.

```bash
scripts/build-app.sh
```

Tayyor ilova `dist/Chinni.app` da paydo boʻladi. Testlar: `swift test`.
