# Qanday ishlaydi

## Worktree qarori (`WorktreeScanner.inspect`)
- Bloklanadi: ichida ishlayotgan jarayon bor, git qulflagan, commit faqat shu yerda (branch, tag, serverda yoʻq).
- Koʻrib chiqiladi: saqlanmagan oʻzgarish, tugallanmagan merge/rebase, ichida boshqa repozitoriy, gitʼda yoʻq noyob fayl (`.env` kabi, asosiy papkada aynan nusxasi boʻlmasa), yuborilmagan commit.
- Bexatar: qolgani. Oldindan belgilash uchun yana ikki shart: `.claude/worktrees` ichida va 3 kun tegilmagan.
- Olib tashlashdan oldin hammasi qayta tekshiriladi. Yangi holat paydo boʻlsa, toʻxtaydi.
- Bexatar worktree Savatga koʻchgach git yozuvi `git worktree remove` bilan olinadi. Koʻrib chiqiladiganlarda yozuv qoladi, shunda Savatdan qaytarilsa ishlayveradi.

## Worktree ichidagi kesh (`buildCache`)
Worktree qolishi kerak boʻlsa, ichidagi qayta yigʻiladigan papkalar alohida taklif qilinadi. Shart: git uni eʼtiborsiz qoldiradi va nomi asbobga xos (`node_modules`) yoki yonida yigʻish fayli bor (`build` + `build.gradle`). Yalangʻoch `out` ishonchsiz: ichida soatlab yaratilgan audio chiqqan.

## Hajm
`BulkMeasure` `ATTR_CMNEXT_PRIVATESIZE` ni oʻqiydi: APFS klonlari bilan umumiy bloklar sanalmaydi. Koʻrsatilgan son kafolatlangan eng kam miqdor. `du` koʻproq koʻrsatadi.

## Shriftlar
Red Hat Display (sarlavha, katta raqam) va Red Hat Text (matn), ikkalasi Google Fonts, OFL litsenziyasi `Resources/Fonts` da. Harf oraligʻi, qalinlik va qator oraligʻi `Fonts.swift` dagi `DisplayType` da. Almashtirilsa, yangisida Ö Ğ Ş Ç ʼ harflari va bir xil kenglikdagi raqamlar (`tnum`) boʻlishi shart, aks holda sanayotgan raqam titraydi. Fayllar asl nusxadan bir joyda farq qiladi: aslida `tnum` 9 raqami qalinlik oʻzgarganda kengayib ketardi, shu tuzatilgan (9 ning kengligi hamma qalinlikda 600, `HVAR` olib tashlangan). Buni `FontTests` tekshiradi, Google Fonts'dan qayta yuklansa, xato qaytadi. Sanaydigan va ustundagi raqamga `digits: true`, qolganiga tabiiy kenglik. DEBUG yigʻma shriftni repodan oʻqiydi, tayyor ilova oʻz ichidan. Fayl topilmasa tizim shrifti ishlaydi.

## Nomi
Fayl `Chinni.app`, Finder va menyuda "Çinni": `LSHasLocalizedDisplayName` va `uz.lproj/InfoPlist.strings`. `CFBundleDisplayName` fayl nomi bilan bir xil qolishi kerak, boʻlmasa Finder tarjimani koʻrsatmaydi.

## Yangilanish
- Sparkle har ochilganda GitHubʼdagi eng soʻnggi relizning `appcast.xml` faylini oʻqiydi. Yangisi boʻlsa yon panelda xabar chiqadi, rozilik berilmaguncha hech narsa yuklanmaydi.
- Zip ham, `appcast.xml` ham EdDSA bilan imzolanadi (`SURequireSignedFeed`). Maxfiy kalit login keychainʼda, `chinni` nomi bilan, zaxira nusxasi loyiha egasida. Repoga hech qachon tushmasin. Yoʻqolsa, tarqatilgan nusxalar yangilana olmaydi.
- Ochiq kalit `Info.plist` dagi `SUPublicEDKey`. Boʻsh boʻlsa yangilanish oʻchiq turadi va `release.sh` toʻxtaydi.
- Sparkle versiyani `CFBundleVersion` boʻyicha solishtiradi, u `VERSION` bilan bir xil.
- Tozalash yoki oʻchirish ketayotganda ilova qayta ochilmaydi (`AppModel.working`). Varaq (sheet) ochiq boʻlsa macOS ilovani yopmaydi, shuning uchun oʻrnatishdan oldin yopiladi.
- Developer ID boʻlmasa hardened runtime oʻchiq: aks holda macOS Sparkleʼni yuklamaydi. Bunday imzoda har yangilanishdan keyin toʻliq disk ruxsatini qayta berish kerak boʻladi.
- `release.sh` ilovani Apple tekshiruvidan oʻtkazadi (`scripts/notarize.sh`, Xcodeʼga kirilgan hisob orqali). Boshqa Macʼda ogohlantirishsiz ochilishi shunga bogʻliq.
- Sinash: `Info.plist` nusxasida boshqa id, sinov kaliti, `http://127.0.0.1` manzili va `NSAllowsLocalNetworking`; keyin `CONFIG=debug KEY_FILE=… INFO=… BASE_URL=… RELEASE_DIR=… scripts/release.sh` va `CHINNI_UPDATE=install`.

## Qidiruv (`SmartQuery`, `SearchIndex`)
- Qoidalar bilan ishlaydi: model ham, tarmoq ham yoʻq. Faqat skanerlar topgan narsalar ichidan qidiradi, shuning uchun 100 MB dan kichik oddiy fayl chiqmaydi.
- Avval harflar bir koʻrinishga keltiriladi (`fold`): Böş, Boʻsh, бўш bir xil. Soʻng qoʻshimchalar kesiladi (`forms`) va gap boʻlaklarga (`Part`) ajratiladi: hajm, muddat, tur, joy, holat, tartib. Qolgan soʻz nom deb olinadi.
- Mavhum soʻzning aniq qiymati boʻlakda yozib koʻrsatiladi: "eski" 6 oy (worktree uchun 1 oy), "katta" 500 MB.
- Xato yozilgan soʻz faqat aynan mos narsa topilmasa taxmin qilinadi. Roʻyxatda bor nom hech qachon kalit soʻzning xatosi deb olinmaydi.
- Yangi soʻz qoʻshilsa, `SmartSearchTests` ga shu soʻzli gap ham qoʻshilsin.
- Hech narsa oldindan belgilanmaydi. Gap oʻzgarib roʻyxatdan chiqqan narsaning belgisi ham olinadi. Oʻchirish odatdagi tasdiq va `Remover` orqali.

## Ogohlantirish (`PileWatch`, `Watch`)
- Doimiy jarayon yoʻq. Foydalanuvchi yoqsa, `SMAppService` launchd agentini roʻyxatdan oʻtkazadi (`Resources/watch.plist`). launchd 11:20 va 17:20 da `Chinni --watch` ni ochadi, u bir marta qarab yopiladi. Kunlik ish bitta: ikkinchi vaqt Mac oʻchiq boʻlgan holat uchun.
- Avval disk qaraladi. Boʻsh joy 20% dan koʻp boʻlsa, worktreeʼlarga tegilmaydi ham. Chegaralar `PileWatch` da va testlarda.
- Haftasiga koʻpi bilan bitta xabar, keyingisi faqat uyum chorakka oʻssa yoki bir oy oʻtsa.
- Kam quvvat rejimida ishlamaydi, batareyada uch kungacha kutadi. 14 repo va 115 qatorda fon ustuvorligida 68 soniya ketdi.
- Toʻliq disk ruxsati boʻlmasa uy papkasi kezilmaydi, aks holda macOS kutilmaganda ruxsat soʻrar edi. Faqat ilovadagi oxirgi tekshiruvda koʻrilgan repozitoriylar qaraladi.
- Faqat xabar beradi. Bu yoʻldan `Remover` chaqirilmasin.
- Sinash: boshqa id bilan DEBUG yigʻma, `CHINNI_SANDBOX` va `CHINNI_TRIAL=9,1000` (boʻsh, jami GB), `--watch`. `CHINNI_WATCH=on|off|status` launchd bilan gaplashadi. Ilova `/private/tmp` da tursa, macOS xabarga ruxsat bermaydi. Sinov nusxasini `dist/sinov.noindex` ga qoʻy: nomi `.noindex` bilan tugagan papka Spotlightʼga tushmaydi. Sinovdan keyin agentni oʻchirib, nusxani olib tashla. Agent ishga tushayotganda ilova koʻchirilsa, oʻsha safar yiqiladi, keyingisi yangi joydan ishlaydi.

## Dasturchi axlati (`DeveloperScanner`, `DeveloperTools`)
- Joylar `places(in:)` jadvalida. `SafetyGuard` faqat shu joyning oʻzini yoki bevosita ichidagisini oʻtkazadi, chuqurrogʻini va havolani yoʻq.
- Belgilanadi (`.safe`): vosita oʻzi qayta yaratadigan yoki yuklaydigan kesh. Belgilanmaydi (`.review`): arxiv, emulyator, simulyator, model, sinov brauzeri, nimaligi nomaʼlum `.cache/*`.
- Egasi ochiq boʻlsa yoki kesh ichidagi faylni biror dastur ushlab turgan boʻlsa (`OpenFiles`), belgilanmaydi. Ikkalasi oʻchirish oldidan yana tekshiriladi.
- Simulyator papkasi Savatga koʻchadi, Xcode roʻyxatidagi yozuvi esa faqat Savatdan oʻchirilganda ketadi (`simctl delete`): shungacha qaytarib boʻladi. Ishlab turgani bloklanadi.
- `.tool` elementlari (iOS tizimi, Docker) Savatga tushmaydi, oʻz vositasi darhol oʻchiradi. Shuning uchun hech qachon oldindan belgilanmaydi va oynada shunday deb yoziladi.
- Docker: faqat nomsiz va ishlatilmayotgan obrazlar hamda yigʻish keshi. Volume va konteynerlar taklif qilinmaydi: ichida maʼlumot bor.
- `simctl` `xcrun` siz topiladi: `xcrun` oʻrnatish oynasini ochib yuborishi mumkin. Sandboxʼda haqiqiy vositalar oʻrniga `<sandbox>/bin` dagilar ishlaydi.

## Tuzoqlar
- Ilova koʻchirilsa, launchd uni eski joydan ochmoqchi boʻladi (`EX_CONFIG`), holati esa `enabled` koʻrinadi. Qayta `register` yetmaydi, avval `unregister` kerak: `Watch.registerIfMoved`.
- Bloklovchi ishni `DispatchQueue` ga berib Swift task ichida kutma: testlar qotib qolgan. `BulkMeasure` oddiy `Thread` ishlatadi.
- `resolvingSymlinksInPath` `/private` ni yashiradi, yoʻl solishtirish buziladi. `Workspace.real` ishlat.
- `/usr/bin/git` dasturchi vositalari yoʻq Macʼda oʻrnatish oynasini ochadi. `Git.locate` uni ishlatmaydi.
- Oyna yopilib qolsa lagan chizilmaydi (batareya uchun).
- `build-app.sh` keychainʼda bitta Developer ID boʻlsa oʻshani oladi (`CHINNI_SIGN_IDENTITY` bilan almashtiriladi, `CONFIG=debug` da mahalliy imzo).
