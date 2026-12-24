# Chinni

Mac uchun bepul tozalash ilovasi. Changni artadi, chinni qoladi.

[<img src="docs/img/sayt.png" height="52" alt="Saytni ochish">](https://albatrospromotions.github.io/chinni/)

**[Yuklab olish](https://github.com/AlbatrosPromotions/chinni/releases/latest/download/Chinni.zip)** (macOS 15 va undan yangi, Apple Silicon va Intel). Zipʼni oching va `Chinni.app` ni Applications papkasiga olib oʻting. Yangi versiya chiqsa, ilova oʻzi xabar beradi.

[![Bosh oyna](docs/img/bosh.jpg)](https://albatrospromotions.github.io/chinni/)

- **Claude worktreeʼlari**: saqlanmagan yoki serverga yuborilmagan ishi borlari alohida koʻrsatiladi va oldindan belgilanmaydi.
- **Dasturchi axlati**: Xcode, simulyatorlar, npm, Gradle, Docker va boshqa vositalar qoldigʻi. Ichida maʼlumot boʻlishi mumkin boʻlgani oldindan belgilanmaydi.
- **Keraksiz fayllar**: ilovalar keshi va jurnallar.
- **Katta fayllar**: 100 MB dan kattalari, uzoq ochilmaganlari alohida.
- **Ilovalar**: qoldiqlari bilan birga oʻchirish.
- **Disk xaritasi**: papkalar laganga boʻlak boʻlib chiziladi, bosib ichiga kirasiz.
- **Ogohlantirish**: worktreeʼlar yigʻilib, disk toʻla boshlasa xabar beradi. Oʻzingiz yoqasiz, oʻzi hech narsa oʻchirmaydi.
- **Aqlli qidiruv**: "1 GB dan katta eski videolar" yoki "bir oydan beri ochilmagan worktreeʼlar" deb yozish kifoya. Fayl nomlari Macʼdan tashqariga chiqmaydi.

Hammasi avval Savatga koʻchadi. Butunlay oʻchirish uchun alohida tasdiq soʻraladi.

![Supurish](docs/img/supurish.jpg)

## Yigʻish

macOS 15+ kerak. Xcode 27.3 da yigʻilgan va sinalgan.

```bash
scripts/build-app.sh
```

Tayyor ilova `dist/Chinni.app` da paydo boʻladi. Testlar: `swift test`.
