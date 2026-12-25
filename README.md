<a href="https://albatrospromotions.github.io/chinni/">
  <picture>
    <source media="(prefers-reduced-motion: reduce) and (max-width: 767px) and (prefers-color-scheme:dark)" srcset="docs/img/muqova-tun-telefon-tinch.webp">
    <source media="(prefers-reduced-motion: reduce) and (max-width: 767px)" srcset="docs/img/muqova-telefon-tinch.webp">
    <source media="(prefers-reduced-motion: reduce) and (prefers-color-scheme:dark)" srcset="docs/img/muqova-tun-tinch.webp">
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/img/muqova-tinch.webp">
    <source media="(max-width: 767px) and (prefers-color-scheme:dark)" srcset="docs/img/muqova-tun-telefon.webp">
    <source media="(max-width: 767px)" srcset="docs/img/muqova-telefon.webp">
    <source media="(prefers-color-scheme: dark)" srcset="docs/img/muqova-tun.webp">
    <img src="docs/img/muqova.webp" width="100%" alt="Çinni. Çangni artamiz, çinni qoladi. Mac uçun bepul tozalaş ilovasi. Çang bosgan çinni lagan supurilib, toza böladi.">
  </picture>
</a>

<p align="center">
  <a href="https://github.com/AlbatrosPromotions/chinni/releases/latest/download/Chinni.zip"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/img/tugma-yuklash-tun.webp"><img src="docs/img/tugma-yuklash.webp" height="52" alt="Yuklab oliş"></picture></a>&nbsp;
  <a href="https://albatrospromotions.github.io/chinni/"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/img/tugma-sayt-tun.webp"><img src="docs/img/tugma-sayt.webp" height="52" alt="Saytni oçiş"></picture></a>
</p>

<p align="center">macOS 15 va undan yangi. Bepul, Apple tekşiruvidan ötgan.</p>

<a href="https://albatrospromotions.github.io/chinni/#nima">
  <picture>
    <source media="(max-width: 767px)" srcset="docs/img/worktree-telefon.webp">
    <img src="docs/img/worktree.webp" width="100%" alt="Claude qoldirgan iş nusxalari. Iş tugaydi, worktree diskda qoladi. Çinni içida saqlanmagan yoki yuborilmagan iş bor-yöqligini tekşiradi, faqat bexatarini belgilaydi. Xohlasangiz, yana yiğilganda xabar beradi.">
  </picture>
</a>

<a href="https://albatrospromotions.github.io/chinni/#nima">
  <picture>
    <source media="(max-width: 767px)" srcset="docs/img/tozalash-telefon.webp">
    <img src="docs/img/tozalash.webp" width="100%" alt="Keraksiz fayllar: ilovalar özi qayta yaratadigan keş va jurnallar, oçiq turgan ilovalarnikiga tegilmaydi. Katta fayllar: 100 MB dan kattalari, uzoq vaqt oçilmaganlari alohida körinadi.">
  </picture>
</a>

<a href="https://albatrospromotions.github.io/chinni/#nima">
  <picture>
    <source media="(max-width: 767px)" srcset="docs/img/ilovalar-telefon.webp">
    <img src="docs/img/ilovalar.webp" width="100%" alt="Ilovani izi bilan öçiriş: keşi, sozlamalari va boşqa qoldiqlarini ham topib, ilova bilan birga oladi. Oddiy gap bilan qidiriş: “1 GB dan katta eski videolar” deb yozasiz, Çinni özi tuşunadi.">
  </picture>
</a>

### Heç narsa özi öçmaydi

- **Şubhalisi belgilanmaydi.** Içida saqlanmagan iş yoki noyob fayl bölsa, yonida sababi yoziladi. Tanlov sizga qoladi.
- **Hammasi avval Savatga köçadi.** Kerak bölib qolsa, Savatdan joyiga qaytarasiz.
- **Butunlay öçiriş alohida söraladi.** Şunda ham faqat Çinni köçirgan narsalar öçadi.
- **Fayl nomlari Macʼdan taşqariga çiqmaydi.** Qidiruvga yozganingiz ham.

<a href="https://albatrospromotions.github.io/chinni/">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/img/oyna-tun.webp">
    <img src="docs/img/oyna.webp" width="100%" alt="Çinni oynasi: tozalaş tugagan, lagan yaltirab turibdi. Joyni hozir böşatiş yoki narsalarni Savatda qoldiriş mumkin.">
  </picture>
</a>

### Örnatiş

1. [Chinni.zip](https://github.com/AlbatrosPromotions/chinni/releases/latest/download/Chinni.zip) ni yuklab olib, oçing.
2. `Chinni.app` ni Applications papkasiga olib öting.
3. Oçib, “Tekşiriş” tugmasini bosing.

Yangi versiya çiqsa, ilova özi aytadi. Intel protsessorli Macʼda hali sinab körilmagan.

<details>
<summary>Kodidan yiğiş</summary>

macOS 15 yoki undan yangisi kerak. Xcode 27.3 da yiğilgan va sinalgan.

```bash
scripts/build-app.sh
```

Tayyor ilova `dist/Chinni.app` da paydo böladi. Testlar: `swift test`.

Şu sahifadagi rasmlar `docs/readme/make.mjs` bilan yiğiladi.

</details>
