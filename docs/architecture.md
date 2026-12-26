# Qanday ishlaydi

## Worktree qarori (`WorktreeScanner.inspect`)
- Bloklanadi: ichida ishlayotgan jarayon bor, git qulflagan, commit faqat shu yerda (branch, tag, serverda yoʻq).
- Koʻrib chiqiladi: saqlanmagan oʻzgarish, tugallanmagan merge/rebase, ichida boshqa repozitoriy, gitʼda yoʻq noyob fayl (`.env` kabi, asosiy papkada aynan nusxasi boʻlmasa), yuborilmagan commit.
- Bexatar: qolgani. Oldindan belgilash uchun yana ikki shart: agent papkasida (`isAgentMade`: Claude, Codex, Cursor, Grok, Windsurf) va 3 kun tegilmagan.
- Olib tashlashdan oldin hammasi qayta tekshiriladi. Yangi holat paydo boʻlsa, toʻxtaydi.
- Bexatar worktreeʼning git yozuvi natija sahifasi yopilganda `git worktree remove` bilan olinadi (pastda, "Qaytarish"). Koʻrib chiqiladiganlarda yozuv qoladi, shunda Savatdan qaytarilsa ishlayveradi.

## Worktree ichidagi kesh (`buildCache`)
Worktree qolishi kerak boʻlsa, ichidagi qayta yigʻiladigan papkalar alohida taklif qilinadi. Shart: git uni eʼtiborsiz qoldiradi va nomi asbobga xos (`node_modules`) yoki yonida yigʻish fayli bor (`build` + `build.gradle`). Yalangʻoch `out` ishonchsiz: ichida soatlab yaratilgan audio chiqqan.

## Hajm
`BulkMeasure` `ATTR_CMNEXT_PRIVATESIZE` ni oʻqiydi: APFS klonlari bilan umumiy bloklar sanalmaydi. Lekin faqat klon boʻlishi mumkin fayldan (`EF_MAY_SHARE_BLOCKS`) soʻraydi: hammadan soʻralsa, ishning uchdan ikkisi shunga ketadi. macOS siqqan fayllar esa "0" deb javob beradi, vaholanki oʻchirilsa joyi boʻshaydi. Papka oʻqiydigan iplar butun ilovada toʻrttadan oshmaydi (`Readers`): M1 Pro da 8 tasi 4 tasidan ikki barobar sekin. Koʻrsatilgan son kafolatlangan eng kam miqdor. `du` koʻproq koʻrsatadi.

Bir narsa ikki roʻyxatda turishi mumkin (vaqtincha fayl va ilova qoldigʻi, loyiha nusxasi va ichidagi katta fayl). "Umumiy"dagi son, tasdiqlash oynasi va tozalashning oʻzi `CleanItem.once` dan oʻtadi: bir marta sanaladi, bir marta koʻchadi. Boʻlimlar hajmini oʻzicha qoʻshma. Boshqa nomi (hard link) bor katta fayl taklif qilinmaydi: oʻchirilsa ham joy boʻshamaydi.

## Yozuv
Shrift bitta: macOS ning oʻz shrifti (San Francisco), uch tilda ham. Ilova ichida shrift fayli yoʻq. Bezakli shriftlar (Noto Serif, keyin Red Hat) ikki marta "oʻqish qiyin" deb qaytarilgan.

- Oʻlchamlar `Fonts.swift` da nomlangan va boshqasi qoʻshilmaydi: matn uchun beshta (`TextSize`: 12, 13, 14, 15, 16), sarlavha va katta raqam uchun beshta (`DisplaySize`: 18, 22, 28, 34, 42). 12 dan kichik yozuv yoʻq. `fitting:` faqat oʻlchamni joyning oʻzi belgilaganda (xarita boʻlagi, kichik oynadagi sarlavha).
- Qator nomi `.body`, uning izohi `.note`, tor joydagi izoh `.small`.
- Kulrang matnga `.soft`, belgi va tugma ishoralariga `.faint`. SwiftUI ning `.secondary` va `.tertiary` ranglari matnga ishlatilmaydi: yorugʻ oynada kontrasti 3,9:1, oʻqish uchun kamida 4,5:1 kerak. `.soft` 5,9:1 dan yuqori. macOS da "kontrastni oshirish" yoqilsa, ikkalasi yana toʻqlashadi.
- Bosiladigan soʻz `.buttonStyle(.words)`: tugma rangida, sichqoncha tegsa tagiga chiziladi. Oddiy matndek turgan tugma qoʻshilmaydi.

## Rang
- Butun ilovada bitta moviy (`Palette`): tugma, belgi, oʻlchov chizigʻi. Boʻlimga qarab almashmaydi. `glaze` oq yozuv ostiga, `mark(scheme)` belgi va chiziqqa. Toʻq sariq (`Warn`) faqat ogohlantirish uchun, roʻyxatda u kichik belgi, matnning oʻzi kulrang.
- Bitta narsaning qismlari (xotira, disk xaritasi, disk tarixi) ham moviyning och-toʻqlari: eng kattasi eng toʻqi. `HistoryModel.inks` va `Palette.part` pogʻonalari palitra tekshirgichidan oʻtgan, birortasini oʻzgartirsang, hammasini qayta tekshir.
- Kub xonasida (`isByTheCube`) matn `CubeInk` rangida, varaq kerak boʻlsa `Pane` (sutrang shisha). Karta va qator osti chiziqlari yoʻq: roʻyxat xonaning oʻzida turadi, chetlari `ListFade` bilan soʻnadi.
- Fon va varaqlar `.sheet`, `.heading`, `.dialog` (`Ground`). Yangi `Color(red:…)` yozilmaydi.
- Sanaydigan va ustundagi raqamga `digits: true` (bir xil kenglik), aks holda sanayotgan raqam titraydi.
- GitHub sahifasi rasmlari hali eski shriftda, ularning fayllari `docs/readme/fonts` da.

## Tillar (`Language`, `Phrase`, `Translations`)
- Koddagi matn oʻzbekcha va tarjimaning kaliti ham shu. Yangi matn: `tr("…")`, keyin `Translations.swift` ga uch qator (oʻzbekcha, ruscha, inglizcha). Atamalar lugʻati shu fayl boshida. Unutilgan matnni `LanguageTests` topadi.
- Saqlanadigan matn (`CleanItem.note`, `group`, `notice`) `String` emas, `Phrase`: u koʻrsatilganda tarjima boʻladi, til almashsa roʻyxat ham almashadi. Fayl va papka nomi `.plain(nom)`.
- `%1` birinchi qiymat, `{1:файл|файла|файлов}` va `{1:file|files}` songa mos shakl. Songa mos shakl uchun son `Int` holida berilsin.
- Yangi oʻrnatilgan ilova Macʼning tiliga ergashadi (`language` = `auto`), notanish tilda inglizcha. 0.5.0 gacha oʻrnatilgan nusxa oʻzbekcha qoladi. Tanlangan til `AppleLanguages` ga ham yoziladi, macOS menyusi va ruxsat soʻrovi keyingi ochilishda shu tilda boʻladi.
- Tanlagich ilova nomi yonida va menyuda. `--watch` ham shu tilda yozadi.
- Yon panel tor: ruscha boʻlim nomi 14 harfdan oshmasin, sarlavha qatori ham 14 harf atrofida.
- Yangilik matni: `docs/releases/<versiya>.ru.txt` va `.en.txt` (ixtiyoriy) `appcast.xml` ga `notes-ru`, `notes-en` boʻlib tushadi, eski versiyalar ularni koʻrmaydi.
- Sinash: `CHINNI_LANG=ru|en|uz` (hech narsa saqlamaydi), `CHINNI_SPEAK=en` yurish oxirida tilni almashtiradi.

## Nomi
Ekranda hamma tilda "Cubeam", fayl `Cubeam.app`. 2026-12-26 gacha "Çinni" edi. **Oʻzgarmaydi**, har biriga odamlardagi nusxa bogʻlangan:
- bundle id `uz.chinni.app` va undan yasalgan `.menu`, `.watch`: toʻliq disk ruxsati, sozlamalar, `Application Support` dagi yozuvlar;
- `SUPublicEDKey`, keychainʼdagi `chinni` kaliti va `SUFeedURL` manzili: eski nusxalar yangilanishni shu yerdan oladi;
- paket ichidagi `Chinni` va `ChinniMenu` dasturlari (launchd va eski menyu qatori shu nomni ochadi), `chinni://` havolasi, fikr xabarining `#chinni` qatori;
- Swift target, papka va tur nomlari.

Fayl nomi: Sparkle yangi versiyani eski joyga, eski nom bilan qoʻyadi, yaʼni 0.9.1 dan oʻtgan odamda fayl `Chinni.app` boʻlib qoladi, ichida va menyuda "Cubeam". Uni ilova yopiq paytda qoʻlda qayta nomlasa boʻladi: menyu qatori (`BarControl.show`) va kunlik qarash (`Watch.registerIfMoved`) yangi joydan qayta roʻyxatga olinadi.
Ilova oʻzini fayl nomidan yoki bundle id dan taniydi (`Program.isOwn`): oʻzini "band dastur" deb koʻrsatmaydi va yopishni taklif qilmaydi.
macOS `.lproj/InfoPlist.strings` dagi nomni faqat `CFBundleDisplayName` fayl nomi bilan bir xil boʻlsa koʻrsatadi (`LSHasLocalizedDisplayName`). Yangilangan Macʼda fayl `Chinni.app` boʻlib qoladi, shuning uchun `Info.plist` da `Chinni` turadi: u yerda ham "Cubeam" chiqadi. `Cubeam.app` da ham nom toʻgʻri. Ikkalasi sinov nusxasida tekshirilgan, "Cubeam" ga qaytarma.

Belgi: `Resources/Cubeam.icon` (Icon Composer: yorugʻ, qorongʻi, shaffof, boʻyalgan) `Assets.car` ga, `Cubeam.iconset` esa eski macOS uchun `Cubeam.icns` ga yigʻiladi (`scripts/make-icon.sh`). Nur ustuni (`shula`) kub ustida, `screen` aralashuvi bilan: ostida tursa xira chiqadi.

Shu nom bilan birinchi versiya chiqqanda (har biri alohida ruxsat bilan): README va sayt matni hamda rasmlari, yuklash havolasi `Cubeam.zip` ga (`release.sh` eski havola uchun `Chinni.zip` nusxasini ham qoʻyadi). Telegram boti 2026-12-27 da oʻtdi: nomi, tavsifi, rasmi va yozuvlari Cubeam, manzili `@chinni_fikr_bot` va `#chinni` belgisi eskicha (chiqqan versiyalar shular orqali yozadi). Repo nomi oʻzgartirilsa, eski `appcast.xml` manzili ochilishini tekshir.

## Yangilanish
- Sparkle har ochilganda GitHubʼdagi eng soʻnggi relizning `appcast.xml` faylini oʻqiydi. Yangisi boʻlsa yon panelda xabar chiqadi, rozilik berilmaguncha hech narsa yuklanmaydi.
- Zip ham, `appcast.xml` ham EdDSA bilan imzolanadi (`SURequireSignedFeed`). Maxfiy kalit login keychainʼda, `chinni` nomi bilan, zaxira nusxasi loyiha egasida. Repoga hech qachon tushmasin. Yoʻqolsa, tarqatilgan nusxalar yangilana olmaydi.
- Ochiq kalit `Info.plist` dagi `SUPublicEDKey`. Boʻsh boʻlsa yangilanish oʻchiq turadi va `release.sh` toʻxtaydi.
- Yuklash hisobi `DownloadPace` da (tezlik oxirgi 3 soniyaniki). Maʼlumot soniyasiga minglab marta keladi, shuning uchun u kuzatilmaydi: oyna uni soniyasiga 5 marta oʻzi oʻqiydi.
- Oynani serversiz koʻrish: `CHINNI_UPDATE=available|downloading|silent|verifying|waiting|installing|failed`.
- Sparkle versiyani `CFBundleVersion` boʻyicha solishtiradi, u `VERSION` bilan bir xil.
- Tozalash yoki oʻchirish ketayotganda ilova qayta ochilmaydi (`AppModel.working`, "Oynani yopish va chiqish"ga qarang). Varaq (sheet) ochiq boʻlsa macOS ilovani yopmaydi, shuning uchun oʻrnatishdan oldin yopiladi.
- Developer ID boʻlmasa hardened runtime oʻchiq: aks holda macOS Sparkleʼni yuklamaydi. Bunday imzoda har yangilanishdan keyin toʻliq disk ruxsatini qayta berish kerak boʻladi. macOS ruxsatni imzo bilan birga yozadi: ad-hoc nusxaga berilgan ruxsat Developer ID li nusxaga oʻtmaydi, tugma yoqiq koʻrinsa ham. Tugmani oʻchirib yoqish yetmaydi, `−` va `+` kerak. Jurnalda: tccd "Failed to match existing code requirement".
- `release.sh` ilovani Apple tekshiruvidan oʻtkazadi (`scripts/notarize.sh`, Xcodeʼga kirilgan hisob orqali). Boshqa Macʼda ogohlantirishsiz ochilishi shunga bogʻliq.
- Sinash: `Info.plist` nusxasida boshqa id, sinov kaliti, `http://127.0.0.1` manzili va `NSAllowsLocalNetworking`; keyin `CONFIG=debug KEY_FILE=… INFO=… BASE_URL=… RELEASE_DIR=… scripts/release.sh` va `CHINNI_UPDATE=install`.
- 0.9.1 dan Cubeamʼga oʻtish shu yoʻl bilan sinalgan (2026-12-26): oʻzi yangilanadi, til, koʻrinish va menyu qatori saqlanadi, fayl nomi qoʻlda almashtirilgach kirishda ochilish va kunlik qarash yangi joydan ishlaydi. Tuzoq: mahalliy imzoli nusxada macOS fon dasturini imzoning aniq izi (cdhash) bilan eslab qoladi, shuning uchun yangilangandan keyin `register` "invalid parameter" beradi. Developer ID da bunday emas. Koʻchirish va nom almashtirishni yangilanmagan nusxada, hali ishlatilmagan id bilan sina. Har `register` da macOS bildirishnoma chiqaradi.
- 0.9.1 dan 0.10.0 ga oʻtish chiqarishdan oldin haqiqiy Developer ID bilan ham sinalgan (`CONFIG=debug CHINNI_SIGN_IDENTITY=…`): sozlamalar va kirishda ochilish saqlanadi, nom almashtirilgach ham yangi joydan ishlaydi.
- Sinov nusxasida Sparkleʼning `Updater.app` iga ham `LSBackgroundOnly` qoʻy: oʻrnatish choʻzilsa, u oldinga chiqadi.

## Oʻrnatish oynasi (`Cubeam.dmg`)
- Birinchi marta yuklab oluvchilar uchun: ikki marta bosilsa, bezatilgan oyna ochiladi, Cubeam oʻngdagi Applications ustiga sudraladi. Yangilanish unga tegmaydi: Sparkle avvalgidek `Cubeam.zip` ni oladi, shuning uchun zip har relizda qoladi.
- `scripts/make-dmg.sh` yigʻadi, `release.sh` uni oʻzi chaqiradi. Oyna tartibini (`.DS_Store`) `scripts/dmg-layout.py` yozadi: Finder ochilmaydi, ekranga hech narsa chiqmaydi.
- Surat: `docs/dmg/art.html`, `node docs/dmg/make.mjs` uni `Resources/dmg.tiff` ga chizadi (oddiy va Retina bitta faylda). Kub chizgichi saytniki. Belgilar joyi `art.html` va `make-dmg.sh` da bir xil boʻlsin.
- Yozuv yoʻq: nomlarni Finder yozadi. Suratli oynada u yozuvni qorongʻi koʻrinishda ham qora qiladi (macOS 26 da koʻrilgan), shuning uchun xona doim yorugʻ va nomlar oq yuzaga tushadi.
- Begona Macʼda koʻrilgan (GitHub Macʼlari, brauzerdan yuklangandek belgilangan, imzosiz 0.11.0 DMG): macOS 15.8, 26.7 va 27.0 da oyna ogohlantirishsiz ochiladi, sudrab oʻrnatilgan ilova odatdagi "Internetdan yuklangan, ochilsinmi?" savolidan keyin ishga tushadi. Tekshirilmagan ilova oʻsha yerda toʻxtatiladi.
- Ilova Applicationsʼga sudralmay, shu oynaning oʻzida ochilsa ham ishlaydi, lekin menyu qatoridagi belgi chiqmaydi va yangilana olmaydi. Shuning uchun har ochilganda buni aytadi va oynaga qaytaradi (`InstallNote`, `InstallWindow`). Applicationsʼda shu yoki yangiroq versiya boʻlsa, oʻshani ochishni taklif qiladi.
- Qayerdan ochilgani: macOS yuklangan ilovani `/AppTranslocation/` dagi yashirin nusxadan yurgizadi, asl joyini `statfs` dagi `f_mntfromname` aytadi. Asl joyi yozib boʻlmaydigan diskda (DMG) boʻlsagina gap chiqadi: Applications yoki Downloadsʼdagi belgilangan ilova ham yashirin nusxadan yuradi, unga bu gap toʻgʻri kelmaydi.
- Bu oynani koʻrish: debug yigʻmada `CHINNI_PLACE=window` yoki `installed`.
- Oyna sarlavhasi macOS 26 dan 32, undan oldin 28 nuqta: surat koʻrinadigan joydan 8 nuqta baland.
- Apple tekshiruvi: ichidagi ilova har doim tekshirilgan. DMG ning oʻzini Xcode yubora olmaydi, `notarytool` ga login keychainʼda `cubeam` yozuvi kerak (bir marta, hisob egasi: `xcrun notarytool store-credentials cubeam --team-id AZJM2XJ794`). Yozuv boʻlsa `release.sh` DMG ni imzolaydi, tekshiruvdan oʻtkazadi va tasdigʻini ichiga qoʻyadi. Boʻlmasa DMG imzosiz qoladi.
- README ning uch tili va sayt (`gh-pages`: `index.html`, `words.txt`, keyin `node pages.mjs`) 0.11.0 dan beri `releases/latest/download/Cubeam.dmg` ga olib boradi.

## Qidiruv (`SmartQuery`, `SearchIndex`)
- Qoidalar bilan ishlaydi: model ham, tarmoq ham yoʻq. Skanerlar topgan narsalar va uy papkasidagi oddiy fayllar ichidan qidiradi.
- Oddiy fayllarni (`EverydayFiles`) Macʼning Spotlight roʻyxati beradi: faqat nom, hajm, vaqt; ichidagi matn emas. Library, yashirin papkalar, `node_modules`, ilova va fototeka ichi, faqat iCloudʼda turgan fayllar chiqmaydi. Hammasi `.review`, oldindan belgilanmaydi. Sandboxʼda Spotlight oʻrniga papka oʻqiladi.
- Spotlight keragidan koʻp soʻraladi, oxirgi saralashni `SearchIndex` qiladi. Koʻp qisqa bosh harfli naqsh sekin; tartib: soʻzning oʻzi, keyin boshqa tildagi maʼnosi, keyin imlo xatosi.
- Oxirgi ishlatilgan vaqt (`LastUse`): `atime` yaramaydi, uni zaxira va indekslash ham yangilaydi. "Ochilgan" va "qoʻshilgan" vaqtlari olinadi.
- Notanish soʻz qolgan shartlar yetarli boʻlsa tashlab ketiladi va chizib koʻrsatiladi. Boʻsh natijada `obstacles` (qaysi shart xalaqit berdi) va `nearest` (oʻxshash nom) chiqadi.
- Iboralar toʻplami: `Tests/ChinniCoreTests/SearchPhrases.swift`. Yomon ishlagan gap topilsa, avval shu yerga qator qoʻsh.
- Avval harflar bir koʻrinishga keltiriladi (`fold`): Böş, Boʻsh, бўш bir xil. Soʻng qoʻshimchalar kesiladi (`forms`) va gap boʻlaklarga (`Part`) ajratiladi: hajm, muddat, tur, joy, holat, tartib. Qolgan soʻz nom deb olinadi.
- Mavhum soʻzning aniq qiymati boʻlakda yozib koʻrsatiladi: "eski" 6 oy (worktree uchun 1 oy), "katta" 100 MB, yaʼni "Katta fayllar" chegarasining oʻzi (`LargeFileScanner.minimum`). Ilovalarda va "ulkan" soʻzida 500 MB: ilovalarning deyarli hammasi 100 MB dan katta.
- Xato yozilgan soʻz faqat aynan mos narsa topilmasa taxmin qilinadi. Roʻyxatda bor nom hech qachon kalit soʻzning xatosi deb olinmaydi.
- Yangi soʻz qoʻshilsa, `SmartSearchTests` ga shu soʻzli gap ham qoʻshilsin.
- Bitta narsaning belgisi hamma joyda bitta: qidiruvda boʻlimdagi belgisi koʻrinadi, qayerda oʻzgarsa, ikkinchisida ham oʻzgaradi (`AppModel.share`, `SectionModel.follow`). Boʻlimlarda yoʻq oddiy fayl oldindan belgilanmaydi. Gap oʻzgarib roʻyxatdan chiqqan narsaning belgisi qidiruvda olinadi, boʻlimida qoladi. Oʻchirish odatdagi tasdiq va `Remover` orqali.
- Esc gapni birinchi marta faqat belgilab qoʻyadi, ikkinchisida oʻchiradi. Roʻyxatda turgan boʻlsa, avval matnga qaytaradi.

## Ogohlantirish (`PileWatch`, `Watch`)
- Doimiy jarayon yoʻq. Foydalanuvchi yoqsa, `SMAppService` launchd agentini roʻyxatdan oʻtkazadi (`Resources/watch.plist`). launchd 11:20 va 17:20 da `Chinni --watch` ni ochadi, u bir marta qarab yopiladi. Kunlik ish bitta: ikkinchi vaqt Mac oʻchiq boʻlgan holat uchun.
- Avval disk qaraladi. Boʻsh joy 20% dan koʻp boʻlsa, worktreeʼlarga tegilmaydi ham. Chegaralar `PileWatch` da va testlarda.
- Haftasiga koʻpi bilan bitta xabar, keyingisi faqat uyum chorakka oʻssa yoki bir oy oʻtsa.
- Kam quvvat rejimida ishlamaydi, batareyada uch kungacha kutadi. 14 repo va 115 qatorda fon ustuvorligida 68 soniya ketdi.
- Toʻliq disk ruxsati boʻlmasa uy papkasi kezilmaydi, aks holda macOS kutilmaganda ruxsat soʻrar edi. Faqat ilovadagi oxirgi tekshiruvda koʻrilgan repozitoriylar qaraladi.
- Faqat xabar beradi. Bu yoʻldan `Remover` chaqirilmasin.
- Sinash: boshqa id bilan DEBUG yigʻma, `CHINNI_SANDBOX` va `CHINNI_TRIAL=9,1000` (boʻsh, jami GB), `--watch`. `CHINNI_WATCH=on|off|status|opened` launchd bilan gaplashadi. Ilova `/private/tmp` da tursa, macOS xabarga ruxsat bermaydi. Sinov nusxasini `dist/sinov.noindex` ga qoʻy: nomi `.noindex` bilan tugagan papka Spotlightʼga tushmaydi. Sinovdan keyin agentni oʻchirib, nusxani olib tashla.

## Menyu qatori (`Sources/ChinniCore/Vitals`, `Sources/Chinni/Bar`)
- Alohida kichik ilova: `Cubeam.app/Contents/Library/LoginItems/ChinniMenu.app`. Ichidagi dastur `Chinni` ning nusxasi, qaysi biri ekanini bundle id aytadi (`….menu`, `BarControl.isHelper`). Shrift va rasmlarni asosiy ilovadan oʻqiydi. Versiya yoki joy farq qilsa (`BarControl.stamp`), asosiy ilova uni qayta ochadi, kirishda ochilishni ham yangi joydan roʻyxatga oladi (`show`).
- `unregister` macOS kirishda ochgan nusxani majburan (SIGKILL) toʻxtatadi, `register` esa darhol yangisini ochadi. Shuning uchun avval `quit`, keyin `unregister`; `register` dan keyin yana `open` qilinmaydi. Aks holda ikkinchisi chekinadi va macOS "ChinniMenu больше не открыта" deb oyna chiqaradi. Panelda "kirishda ochilsin" oʻchirilsa, oʻrniga `--take-over` bilan boshqasi ochiladi.
- Sinashda macOS ochgan nusxa `ps` da yoʻl bilan emas, `….menu` nomi bilan koʻrinadi. Unga buyruq `defaults write <id> bar.try "wait 2; login off"` orqali beriladi (DEBUG).
- Yopiq turganda 20 soniyada bir yengil qarash (`Monitor.glance`: belgi va boʻsh joy) va doimiy yozuv (`Recorder`, pastda), ochilganda 2 soniyada bir toʻliq (`look`), sekin narsalar (batareya salomatligi, SSD, Bluetooth) bir daqiqada koʻpi bilan bir marta (`slow`). Panel yopiq boʻlsa kub chizilmaydi.
- **Koʻrinishi**: tepada bitta gap, oʻrtada bitta kub, pastda bitta tugma. Hech narsa faqat kursor ostida koʻrinmaydi. `Matter` eng muhim bitta narsani tanlaydi (band dastur, qotish, muammo, bekor ilovalar), `BarScene` har sahifaning gapi, kubi, kataklari va qatorlarini beradi (chizish yoʻq), `BarRoot` ularni chizadi, `BarModel` sahifa, savol, javob va klaviaturani yuritadi. Har boʻlakning toʻliq sahifasi "Hammasi" ostida: vaqt chizigʻi, dasturlar, raqamlar.
- **Asosiy oqim kutmaydi**: panel shu yerda qotardi. Tizimdan sekin javob oladigan narsa boshqa oqimda soʻraladi: kub uchun kadr (`NextPicture`), Wi‑Fi (`WiFi.turn`, nomi `NetworkState.wifiName`), ilova turi (`App.waits`), dasturchi papkalari, ilova belgilari (`AppPicture`). Yangi narsa qoʻshsang, `body` ichida va bosilganda `CoreWLAN`, `NSWorkspace.icon`, `Bundle(url:)` yoki fayl oʻqish boʻlmasin.
- Wi‑Fiʼni qayta ulash avval soʻraydi: bir necha soniya internet uziladi. Oʻchirib yoqqandan keyin yonmasa, besh martagacha qayta urinadi. Haqiqiy Wi‑Fiʼda sinalmagan.
- Kub asosiy oynaniki bilan bitta chizgichda (`CubeView`), boʻlaklari `Cube/BarBody.swift` da. Ekrandagi nomlar joyini ham oʻsha aytadi.
- **Bekor turgan ilova** (`Idler`): oldingi oynada emas, ovoz chiqarmayapti, Macʼni uxlatmay turgani yoʻq, 3 soatdan beri oldinda boʻlmagan, saqlanmagan ishi yoʻq. "Böşatiş" faqat oddiy yopish soʻrovini yuboradi, majburlamaydi. Nima yopilishi oldin nomi bilan koʻrinadi, belgisini olib qoldirsa boʻladi.
- **Tashqi manzil** (`Outside`): faqat Internet sahifasi ochilganda `api.ipify.org` dan soʻraladi, tarmoq oʻzgarmaguncha qayta soʻralmaydi. Soʻrovda Mac yoki ilova haqida hech narsa yoʻq.
- Menyu qatoridagi belgi faqat `BarGlyph.swift` da chiziladi: tinch paytda kub yigʻiq, muammo boʻlsa ochiq.
- Sinash (DEBUG): `--bar`, `CHINNI_BAR="mac/light disk+/dark disk+/light/week"` (sahifalar ketma-ket, `+` "Hammasi"), `CHINNI_BAR_DEMO=calm|idle|many|login|busy|full|filling|frozen|low`, `CHINNI_BAR_PLAY="move x y; click; key down; pic"`. Namunada nusxa olish haqiqiy buferga yozmaydi.
- **Doimiy yozuv** (`Recorder`, `Tape`): panel yopiq boʻlsa ham har soniyada protsessor, xotira, disk, tarmoq va quvvat, ularning ortida turgan dasturlar bilan. Faqat xotirada, oxirgi bir soat. Panel `series` (grafik), `moment` (oʻsha soniyada kim) va `freezes` ni soʻraydi.
  - Kim qancha ishlatgani jarayonlardan emas, macOS yadrosining "coalition" hisobidan olinadi (`Ledger`): ilova va uning hamma yordamchilari, tugab ketganlari ham, tizim xizmatlari ham bitta hisobda, admin huquqisiz. Tuzilma hujjatsiz, shuning uchun 23-soʻzi (7) tekshiriladi, mos kelmasa nomlar chiqmaydi, grafik qoladi.
  - Hisob faqat oʻsadi, shuning uchun qotishdan keyingi birinchi qarash butun qotishni qamraydi. Qotish = navbatdagi qarash 0,5 soniyadan ortiq kechikdi. Har qarash avval ekran xizmatiga (WindowServer) savol beradi: u javob bermasa ham qotish. Uyqu qotish emas (`mach_absolute_time` va `mach_continuous_time` farqi), uygʻongandan keyingi 10 soniya hisobga kirmaydi.
  - Yozuv oqimi `userInteractive`: past darajada u aynan qotish paytida navbat ololmaydi (oʻlchangan: 224 ms kechikish, bunda 14 ms). `beginActivity` App Napʼdan saqlaydi.
  - Arzonligi: hamma hisob (500 ga yaqin) 4,5 soniyada bir, oradagi soniyalarda faqat ishlayotganlari oʻqiladi. Topilganlar butun Macʼning yuklamasini tushuntirmasa, hamma darhol soʻraladi. Tarmoqni kim ishlatayotgani (`Traffic`) faqat 200 KB/s dan yuqorida yoziladi, vatt ikki soniyada bir. Ekran oʻchganda 10 soniyada bir (`rest`).
  - Sinash: `.build/debug/Chinni --record 30` yozilganini va narxini chiqaradi (`CHINNI_QUIET=1` faqat narxini). Qotishni sinash uchun shu jarayonning oʻzi `SIGSTOP` bilan 2-3 soniya toʻxtatiladi.
- **Orqaga qarash** (`LookBack.swift`): grafik bosilsa yoki surilsa, `BarModel.hold` oʻsha soniyani ushlaydi va sahifada hozirgi holat oʻrniga oʻsha paytdagi dasturlar chiqadi (`Then`). Bosish 10 soniya yaqinidagi choʻqqiga yoki qotishga tortiladi (`meant`), surish esa aynan kursor ostini oladi. Ustun ichida eng baland soniya qoladi (`Second.columns`), choʻqqi yoʻqolmaydi. Esc avval hozirga qaytaradi, keyin sahifadan chiqadi.
- Hujjatsiz funksiyalar (harorat, ventilyator, SSD) ishlash paytida `dlsym` bilan topiladi. Topilmasa, qiymat koʻrsatilmaydi, ilova yiqilmaydi.
- Sozlamalar asosiy ilovaning `UserDefaults` ida (`bar.*`, `disk.history`), til ham oʻsha yerdan.
- **Birinchi sahifa** (`BarHome`, `BarCards`): tepada bitta gap (tartibi: savol, javob soʻzi, ushlangan soniya, qotish, tashxis; "Mac yonganda chiqsinmi" faqat hammasi joyida boʻlsa), ostida ikkitadan kartalar, qatorlar va doimiy uch soʻz. Oʻlchamlar `BarFrame` da. Kursor kelganda faqat fon toʻqlashadi va belgi yorishadi: hech narsa paydo boʻlmaydi, siljimaydi (`.spot`, `Touch`). Soʻz (`Deed`) doim koʻrinadi, uch nuqta "avval soʻrayman" degani.
- Kartadagi grafik (`Spark`) oxirgi 5 daqiqa (`BarModel.reach`), hammasida bir xil vaqt. Kursor bitta kartada oʻsha soniyani koʻrsatadi, bosish hammasida ushlaydi (`hold(_:by:)`, `by` sabab qaysi oʻlchovdan qidirilishini aytadi) va tepada `PastHead` chiqadi. Hisob `Strip` da, ichki sahifadagi katta grafik ham shundan foydalanadi. Ushlangan soniya sahifa almashganda qoladi, 5 daqiqadan eskirsa birinchi sahifada qoʻyib yuboriladi.
- `alert` (`BarText.alert`) va izoh bitta 12 pt qatorda: sigʻmasa izoh tushib qoladi, ogohlantirish qoladi. Yangi soʻzni ruschada tekshir (`BarText.brief` ruscha va inglizcha qisqaroq).
- Hech narsa soʻramasdan toʻxtatilmaydi. Ilovaga ⌘Q kabi yopilish soʻrovi, boshqa jarayonga SIGTERM (`Stopper`); majburlab oʻldirish yoʻq. Pid boshlangan vaqti bilan birga solishtiriladi. Tizim jarayonlari va boshqa foydalanuvchiniki rad etiladi.
- "Unutilgan" server: bir kundan beri ochiq, hech kim ulanmagan, maʼlumotlar bazasi yoki Docker emas, uni launchd yoki boshqa dastur ushlab turmaydi va Herd/Valet sayti unga yoʻnaltirilmagan (`Keepers`). launchd ushlab turganini SIGTERM toʻxtata olmaydi, qayta yonadi: unga `launchctl bootout` ishlatiladi va keyingi kirishda yana yonishi aytiladi.
- Claude, Claude Code va boshqa vositalar ilova sifatida yopish uchun taklif qilinmaydi (`Program.holdsWork`): ish yarmida qoladi. Loyiha sahifasida alohida, ogohlantirish bilan toʻxtatiladi.
- Paneldan fayl oʻchirilmaydi. Tozalash tugmasi asosiy ilovani ochadi (`chinni://check`, `chinni://map`), u faqat tekshiradi. `chinni://trash` Chinni oʻzi koʻchirgan narsalarni oʻchirish savolini ochadi, javob va oʻchirish ilovada (`AppModel.showWaiting`).
- `--trash-size` ikki son beradi: butun Savat va undan Chinni koʻchirgani (`TrashLedger`).
- Majburan yopish faqat odob bilan soʻralganidan va ikkinchi "ha"dan keyin (`Word.harsher`). Bazaga taklif qilinmaydi: yozib turgani buzilishi mumkin. Pid boshlangan vaqti bilan birga tekshiriladi.
- Xotira holati uchun soʻz `MemoryState.strain` dan olinadi, `pressure` dan emas: u kelib-ketib turadi va sarlavha bilan karta ikki xil gapirib qolardi.
- Disk `FileManager.unmountVolume` bilan uziladi: panelni kuttirmaydi va xatosida faylni ushlab turgan dastur pidʼi bor.
- Savat hajmini asosiy ilova sanaydi (`--trash-size`), chunki toʻliq disk ruxsati unda. Kirishda ochilishni ham u roʻyxatga oladi (`--bar-login`). Ikkalasi `OwnName` orqali, oʻz nomidan ishga tushadi.
- Disk qachon toʻlishi kunlik boʻsh joydan hisoblanadi, kamida 5 kun kerak. Katta tozalash boʻlgan kunlar hisobga kirmaydi.
- Ulangan qurilma quvvati ikki joydan olinadi: `system_profiler` (quloqchin va gʻilofi), u aytmasa macOSʼning batareya vidjeti roʻyxati (`pmset -g accps -xml`, 10 ms, ruxsat kerak emas; `GadgetCharge`). Daraja qurilmaga nomi, boʻlmasa ishlab chiqaruvchi va model raqami boʻyicha beriladi, ikkita bir xil qurilma boʻlsa hech biriga berilmaydi. 0% "hali nomaʼlum" degani.
- Internet tezligi faqat bosilganda, macOSʼning `networkQuality` vositasi bilan oʻlchanadi, har yoʻnalish alohida va navbat bilan: avval yuklab olish (`-u`), keyin joʻnatish (`-d`). Birga oʻlchansa, qaysi raqam yurayotgani bilinmaydi. Qaysi biri ketyapti, tugadi yoki navbatda ekanini `SpeedTest.Run` aytadi. Jonli raqam vositadan emas, tarmoq hisoblagichidan, soniyada ikki marta (`Flow`). `-M` (vaqt chegarasi) faqat macOS 26 dan bor, eskisida berilmaydi: vosita notanish bayroq bilan umuman ishlamaydi.
- Sinash (DEBUG): `--vitals` hamma qiymatni yozadi. `CHINNI_BAR=home|disk|… .build/debug/Chinni --bar` panelni boshqa oynalar ortida, ekran chetidan bir nuqtasi koʻrinadigan qilib ochadi (`screencapture -l` baribir butunini oladi, butunlay tashqarida boʻlsa olmaydi), `CHINNI_BAR_DEMO=calm|login|busy|full|filling|frozen|low` soxta maʼlumot beradi, `CHINNI_BAR_PLAY="move 90 370; click"` haqiqiy sichqonchaga tegmasdan bosib koʻradi. Tayyor nusxada `CHINNI_BAR_TRY="click; wait 5; esc"` menyudagi belgining oʻzini bosadi, `tape /fayl` yozuvni faylga chiqaradi. Orqadagi oynada SwiftUI kursorni sezmaydi, shuning uchun soxta kursor `PointedByHand` orqali aytiladi: kursorga javob beradigan yangi narsa `.pointed` dan foydalansin, `.onHover` dan emas.
- Kirishda ochilish faqat Developer ID bilan imzolangan nusxada ishlaydi. Mahalliy imzoda macOS "Operation not permitted" deydi, panel esa ochilaveradi.

## Keraksiz fayllar (`JunkScanner`, `AppNames`)
- `Library/Caches` dagi papka nomi ilovaning ichki nomi. `AppNames` uni odam biladigan nomga aylantiradi: avval oʻrnatilgan ilovalar, keyin maʼlum nomlar roʻyxati, oxirida nomning oʻzidan taxmin. Bu faqat koʻrsatish uchun, oʻchirish yoʻl boʻyicha. Qidiruv papka nomi bilan ham topadi.
- Ilova oxirgi qarashdan keyin ochilgan boʻlishi mumkin, shuning uchun `Remover` koʻchirishdan oldin yana soʻraydi (`JunkScanner.isOpen`). Katta faylni biror dastur yozayotgan yoki yurgizayotgan boʻlsa (`OpenFiles.workOn`), u ham joyida qoladi.
- Cubeamʼning oʻz fayllari roʻyxatga tushmaydi (`ownBundleID`).
- Ichida `LocalHistory` bor papka (JetBrains, Android Studio) bu yerda chiqmaydi: u kod oʻzgarishlari tarixi, "Dasturchi axlati"da belgilanmagan holda turadi.

## Dasturchi axlati (`DeveloperScanner`, `DeveloperTools`)
- Joylar `places(in:)` jadvalida. `SafetyGuard` faqat shu joyning oʻzini yoki bevosita ichidagisini oʻtkazadi, chuqurrogʻini va havolani yoʻq.
- Belgilanadi (`.safe`): vosita oʻzi qayta yaratadigan yoki yuklaydigan kesh. Belgilanmaydi (`.review`): arxiv, emulyator, simulyator, sinov brauzeri, nimaligi nomaʼlum `.cache/*`. JetBrains va Android Studio papkalari (Local History ichida) va Poetry (loyiha kutubxonalari ichida) ham belgilanmaydi.
- Egasi ochiq boʻlsa yoki kesh ichidagi faylni biror dastur ushlab turgan boʻlsa (`OpenFiles`), belgilanmaydi. Ikkalasi oʻchirish oldidan yana tekshiriladi.
- Simulyator papkasi Savatga koʻchadi, Xcode roʻyxatidagi yozuvi esa faqat Savatdan oʻchirilganda ketadi (`simctl delete`): shungacha qaytarib boʻladi. Ishlab turgani bloklanadi.
- `.tool` elementlari (iOS tizimi, Docker) Savatga tushmaydi, oʻz vositasi darhol oʻchiradi. Shuning uchun hech qachon oldindan belgilanmaydi va oynada shunday deb yoziladi.
- Docker: faqat nomsiz va ishlatilmayotgan obrazlar hamda yigʻish keshi. Volume va konteynerlar taklif qilinmaydi: ichida maʼlumot bor.
- `simctl` `xcrun` siz topiladi: `xcrun` oʻrnatish oynasini ochib yuborishi mumkin. Sandboxʼda haqiqiy vositalar oʻrniga `<sandbox>/bin` dagilar ishlaydi.

## AI agentlar (`AgentScanner`)
Worktreeʼlar boʻlimining davomi: agentlardan qolgan hamma narsa bitta boʻlimda. Worktreeʼlarni `WorktreeScanner`, qolganini `AgentScanner` topadi.
- Yoʻllar faqat jadvallardagi andozalardan chiqadi (`programs`, `spots`, `chatPlaces`). `SafetyGuard` oʻsha andozalarga qayta solishtiradi, havolani oʻtkazmaydi.
- Bir joy ikki boʻlimda chiqmasin: `claimed(in:)` dagi papkalarni `JunkScanner` va `DeveloperScanner` tashlab ketadi. Yangi andoza qoʻshsang, ular oʻzi moslashadi.
- Belgilanadi (`.safe`): dastur keshi, yangisi kelgan eski versiya, 3 kun tegilmagan vaqtinchalik papka. Dastur ochiq boʻlsa yoki fayl band boʻlsa, belgilanmaydi.
- Belgilanmaydi (`.review`): 30 kun tegilmagan suhbat, 7 kunlik yordamchi agent yozuvlari, modellar, Cowork mashinasi, ichida repozitoriy bor vaqtinchalik papka.
- Koʻrsatilmaydi: kirish kalitlari, sozlama, `memory`, reja, skill, plagin, Cursor va Codex suhbatlar roʻyxatini saqlaydigan bazalar, ochiq turgan suhbat, bir kundan yosh vaqtinchalik papka.
- `Pieces`: koʻp fayldan iborat bitta qator (bitta loyihaning eski suhbatlari). Oʻchirish oldidan har biri qayta tekshiriladi: davom ettirilgan suhbat joyida qoladi. Savatga yo hammasi koʻchadi, yo bittasi ham (`Remover` ortga qaytaradi).
- Claude Code terminaldagi suhbatlarni 30 kundan keyin oʻzi oʻchiradi, Claude ilovasidagilarni esa yoʻq. Joyning koʻpini suhbatning oʻzi emas, `subagents` va `tool-results` oladi.
- Ollama modellari umumiy boʻlaklarga ega: faqat shu modelga tegishli boʻlaklar ketadi.
- Cowork mashinasidan `machineKeeps` dagilar qoladi: suhbatlar `sessiondata.img` da. Qolganini Claude qayta yuklaydi, degan taxmin haqiqiy ilovada sinalmagan.
- `~/.cache/huggingface` ni butunligicha olma: kirish kaliti (`token`) shu papkada.
- Sinash: `Chinni --agents` haqiqiy Macʼda nima topilishini yozadi, hech narsaga tegmaydi. `CHINNI_WALK=agents:results CHINNI_LIST=chats` bitta sababning roʻyxatini ochadi.

## Bir xil fayllar (`CopyScanner`, `Copies.swift`)
- Faqat mazmuni aynan bir xil fayllar: hajmi teng boʻlsa, avval toʻrt joyidan namuna, keyin butun fayl SHA-256 bilan solishtiriladi. Nomi hisobga olinmaydi. Haqiqiy uy papkasida 13 soniya ketdi.
- Library, yashirin papkalar, ilova va fototeka ichi, Music, TV, CapCut kabi dasturlarning oʻz papkalari oʻqilmaydi. Loyiha papkasi ham (`.git`, `package.json`, `ProjectSettings` va hokazo): undagi ikki xil nusxa ataylab qoʻyilgan boʻlishi mumkin. Turi nomaʼlum kengaytma taklif qilinmaydi.
- Rasm va videolar 100 KB dan, qolganlari 1 MB dan. Faqat iCloudʼda turgan fayl oʻqilmaydi, aks holda u yuklab olinar edi.
- Faqat haqiqatan boʻshaydigan joy sanaladi. APFS kloni va ikkinchi nomi bor fayl (hard link) joy boʻshatmaydi: ular taklif qilinmaydi, lekin toʻplamda bittasi qoladigan nusxa boʻladi.
- Qoladigani: oʻz papkasida turgan (Downloads va Desktop oxirida), nomida "(1)" yoki "copy" yoʻq, eng avval paydo boʻlgani. Foydalanuvchi boshqasini tanlashi mumkin. Hech narsa oldindan belgilanmaydi.
- Oʻchirishdan oldin (`CopyScanner.confirm`): fayl tekshiruvdan keyin oʻzgarmagan, uni hech bir dastur ochib turmagan va boshqa joydagi nusxasi baytma-bayt bir xil. Oxirgi nusxa shuning uchun hech qachon koʻchmaydi, roʻyxatda xato boʻlsa ham.
- `AppModel.parts` ga kirmaydi: "Umumiy" va qidiruv uni oʻqimaydi.
- Sinash (DEBUG): `CHINNI_WALK=copies:results|ticked|swap|clean`. `Chinni --copies` haqiqiy uy papkasida faqat sonini va vaqtini yozadi, nomlarini emas.

## Disk xaritasi (`DiskMap`, `MapModel`)
- Uy papkasi, ilovalar papkasi, `/Library`, `/opt`, `/usr/local` va `/Users/Shared` bir marta kezilib, har papka hajmi tekis roʻyxatlarda yigʻiladi (millionlab papkaga xotira yetsin). Eng kami 1 MB boʻlganlari daraxtga kiradi, papkada koʻpi bilan 48 ta, qolgani `.small` ga yigʻiladi.
- Hajm qoidasi boshqa boʻlimlar bilan bir xil (`BulkMeasure.list`), shuning uchun bitta papka ikki xil son koʻrsatmaydi. Diskning band qismidan oʻqilgani ayrilsa, "macOS va boşqalar" chiqadi: tizim, swap, ochilmagan papkalar. APFS klonlari birga ishlatadigan joy hech bir papkaniki emas, shuning uchun alohida "Umumiy nusxalar" (`ATTR_CMNEXT_CLONEID`, har guruh bir marta): sinovdagi diskda 68 GB chiqqan.
- Toʻliq disk ruxsati boʻlmasa `Library/Containers` kabi papkalar ochilmaydi, aks holda macOS har safar soʻrardi.
- Xarita hech narsa oʻchirmaydi. Faqat shu joyni tozalay oladigan boʻlimga havola beradi (`MapModel.cleaner`).
- Kubda papkalar pastdan tepaga qavat boʻlib turadi (`MapModel.layers`), boʻsh joy eng tepada: hajmi oʻqilgan paytdagi emas, `AppModel.disk` dagi (`MapModel.free`), shuning uchun hamma sahifada bitta raqam. Oyna oldinda turganda 10 soniyada bir qaraladi (`lookAtRoom`). Mayda papkalar bitta "Boşqa" qavatiga yigʻiladi, u toʻliq roʻyxatni ochadi. Qavatni bossa ichiga kiradi, orqaga `climb`.
- Sinash: `CHINNI_WALK=map:demo` (uydirma disk), `CHINNI_OPEN="Uy papkasi/Projects"`, `CHINNI_SIZE=980x660`.

## Muzlatgich (`Sources/ChinniCore/Freezer`, `Sources/Chinni/Freezer`)
Uzoq ochilmagan loyiha bitta Apple Archive fayliga (`.aar`, LZFSE) siqiladi va `~/Cubeam Muzlatgich/<nom>/` da turadi. Papka ataylab koʻrinadigan joyda va fayl oddiy macOS arxivi: ilova boʻlmasa ham ikki marta bosib ochiladi. Muzdagi nusxa yagona nusxa boʻlib qoladi, shuning uchun tartib qatʼiy:
1. **Koʻrish** (`TreeFacts`): har bir faylning turi, hajmi, vaqti, ruxsati, bayrogʻi, ACL va xattrʼlari yoziladi. Oʻqib boʻlmaydigan, boshqa odamga tegishli, faqat iCloudʼda turgan, boshqa diskdagi yoki quvur/soket kabi narsa boʻlsa, loyiha umuman olinmaydi.
2. **Siqish** (`IceBlock`): vaqtinchalik nomga yoziladi, `F_FULLFSYNC` bilan diskka tushiriladi.
3. **Solishtirish**: arxiv keshsiz (`F_NOCACHE`) qayta oʻqiladi, asli bilan baytma-bayt va barcha belgilari bilan solishtiriladi. Keyin asli yana bir koʻriladi: shu orada oʻzgargan boʻlsa, muzlatish bekor.
4. **Koʻchirish**: `Remover` → `SafetyGuard` orqali, turi `.project`. Koʻchirishdan oldin loyihani shu orada kimdir ochmaganmi, yana soʻraladi (siqish bir necha daqiqa ketadi). Savatga koʻchgandan keyin ham ochiqligi va belgilari tekshiriladi, farq boʻlsa asli joyiga qaytariladi, qaytmasa odamga aytiladi.
5. **Oʻchirish**: alohida tasdiq bilan. Har bir asl oʻchishidan oldin arxiv boshidan oxirigacha yana oʻqiladi va Savatdagi papka aynan muzlatilgani ekani tekshiriladi: arxiv buzuq, papka oʻzgargan, almashgan yoki ochiq boʻlsa, u oʻchirilmaydi.

Eritish: arxiv yashirin papkaga ochiladi, tekshiriladi, keyin `renamex_np(RENAME_EXCL)` bilan joyiga qoʻyiladi, yaʼni bor papkaning ustiga hech qachon yozilmaydi (joy band boʻlsa yoniga boshqa nom bilan). Arxiv faqat shundan keyin ketadi.
- Har fayl uchun SHA-256 arxivning ichida ham bor: LZFSE oʻzi nazorat yigʻindisini saqlamaydi, `muz.json` yoʻqolsa ham buzilgan bayt bilinadi.
- Uzilgan ishning qoldigʻi keyingi roʻyxatda `Freezer.tidy()` bilan yigʻishtiriladi. Tasodifiy lahzada `kill -9` bilan sinalgan: har doim bitta butun nusxa bor.
- Shu nomli papka eski joyda turgani isbot emas. Muzdagi nusxa ortiqcha deb faqat `Remover` ikkalasini baytma-bayt solishtirgandan keyin ketadi (`Freezer.spare`).
- Hajm: 96 ta tasodifiy boʻlak (hajmga qarab tanlangan) siqib koʻriladi. Koʻrsatilgan raqam taxmin, "~" bilan. Klon fayllar hisobga kirmaydi, chunki ular joy boʻshatmaydi.
- Nom oʻzgarishidan oldingi `~/Chinni Muzlatgich` koʻchirilmaydi va qayta nomlanmaydi: u bor boʻlsa, yangi loyihalar ham oʻsha yerga tushadi (`Workspace.freezer`). Roʻyxat, himoya va oʻtkazib yuborish ikkala nomni biladi (`Workspace.freezerNames`).
- Muzlatgich papkasi `SafetyGuard` da `.thawed` dan boshqa hamma turga yopiq, katta fayllar, bir xil fayllar va qidiruv ham uni oʻtkazib yuboradi.
- Qaytarib boʻlmaydigan narsa muzlatishdan oldin rad etiladi: yoʻli juda uzun fayl, yozishni taqiqlagan ACL, odam aʼzo boʻlmagan guruhga alohida huquq bergan fayl.
- Toʻliq disk ruxsati boʻlmasa, macOS Savat roʻyxatini yopadi, lekin dastur oʻzi koʻchirgan papkani oʻqiy va qaytara oladi. Shu ruxsatsiz, haqiqiy Savat bilan Cubeamʼning oʻzida sinalgan (2026-12-25, macOS 27.3): kichik sinov loyihasi muzlatildi, asli Savatdan oʻchirildi, loyiha arxivdan aynan qaytdi. Asl oʻzgargan boʻlsa Savatdan joyiga qaytarish esa faqat sandbox va testlarda. Takrorlash: `CHINNI_SANDBOX` yoniga `CHINNI_REAL_TRASH=1`, dastur boshqa bundle id bilan.
- Olinmaydigan loyihalar: hozir ishlatilayotgan, tashqarida worktreeʼsi bor yoki boshqasining git tarixi unga tayangan, iCloud papkasidagi, siqishdan foyda yoʻq.
- Ayoz (`Frost`) bir marta hisoblanadi: igna qachon paydo boʻlishi (`birth`) saqlanadi, keyin faqat `frost` 0…1 oʻzgaradi. Kartaning naqshi loyiha nomidan chiqadi, doim bir xil.

## Disk tarixi (`Sources/ChinniCore/History`, `Sources/Chinni/History`)
- Savol bitta: "disk nega toʻldi?". Disk xaritasi bilan bitta oʻqishdan chiqadi (`DiskMapScanner.read`), shuning uchun ikkalasi bir marta kezadi va bir xil son beradi.
- Birinchi kundanoq tarix bor: APFS har fayl papkaga qachon kelganini saqlaydi (`ATTR_CMN_ADDEDTIME`). Undan oxirgi 30 kun tiklanadi (`Arrival`, `isTraced`). Oʻchirilgan narsadan iz qolmaydi, oyna buni ochiq aytadi va birinchi kun "yozgan" deydi, "qoʻshdi" demaydi.
- Keyingi kunlar aniq: ikki oʻqish orasidagi farq kim qancha oʻsganini, kelish sanasi va kunlik boʻsh joy qaysi kuni ekanini aytadi (`DiskDiary.note`). Ochilmagan papka "yoʻqoldi" deb hisoblanmaydi.
- Kimniki ekanini `DiskOwners` yoʻldan topadi: dastur, loyiha papkasi, worktree, fotolar. Nomaʼlumi "macOS va boshqalar" boʻlib qoladi va javobga chiqmaydi (`isVague`).
- Yozuv: `Application Support/uz.chinni.app` da bitta fayl, faqat shu Macʼda. Unga faqat `DiaryKeeper` orqali yoziladi: ilova, menyu qatori va `--watch` bir vaqtda yozsa ham sahifa yoʻqolmaydi.
- Kuniga bir marta oʻqiladi (`DiaryRule`: 20 soat, batareyada 72). Menyu qatori asosiy ilovani `--diary` bilan chaqiradi, chunki toʻliq disk ruxsati unda. Odam boʻlimni bir marta ochmaguncha va ruxsat boʻlmasa oʻqilmaydi. "Har kuni yozib borsin" oʻchirilsa ham. Oʻqish 15 daqiqada toʻxtatiladi, band Macʼda ulgurmasligi mumkin: panel keyingi urinishni 6 soatdan keyin qiladi.
- Bashorat `DiskHistory.forecast` dan. Bitta katta oʻrnatish surʼat hisoblanmaydi. 14 kundan uzogʻi faqat soʻz bilan aytiladi (`Ribbon.sight`).
- Ogohlantirish (`FillWatch`, `Watch`): odam yoqsa, 14 kun qolganda bitta xabar, haftasiga koʻpi bilan bir marta; uch kun qolganda yana bitta. Panelda `Diagnosis.Cause.filling` boshqa muammo boʻlmasa chiqadi.
- Kunlar (`DaysBody`, `DaysFacts`): har kun kub toshidan bitta ustun, balandligi GB ga mutanosib, butun oy bitta oʻlchovda. Ketgani yer ostidagi muz boʻlagi. Oldindagi kunlar boʻsh kataklar, toʻq sariq ichi boʻsh ustun disk toʻladigan kun. Avval kichik kub ketadi, keyin ustunlar birin-ketin oʻsadi. Kunlarning ekrandagi oʻrni bitta joyda, `DaysFrame` da: sanalar ham, sichqoncha ham undan soʻraydi.
- Metalʼda `thread` band soʻz.
- Hech narsa oʻchirmaydi. Tozalay oladigan boʻlimga havola beradi (`MapModel.cleaner`).
- Sinash (DEBUG): `CHINNI_WALK=history:demo|first|day|lit|steady` uydirma oy bilan. `--history` haqiqiy diskni oʻqib, birinchi sahifani yozib beradi, hech narsa saqlamaydi. Panel: `CHINNI_BAR_DEMO=filling`.

## AI yordamchi (`Sources/ChinniCore/Assistant`, `Assistant*.swift`)
- Yoʻl: savol → Cubeam bilganlarini yigʻadi (`MacFacts`) → odam nima ketishini koʻradi va belgidan chiqaradi → `AIClient` → `Plan.read` → roʻyxat → odatdagi tasdiq, `Remover`, `SafetyGuard`. AI hech narsani oʻchirmaydi, yopmaydi va belgilamaydi.
- AIʼga fayl yoʻli berilmaydi, faqat qisqa belgi (`j1`, `w2`). Javobdagi belgi yuborilgan qatorlarda boʻlmasa, tashlab yuboriladi (`Plan.ignored`, ekranda aytiladi). Shuning uchun papka nomiga yozilgan "buyruq" ham, AI xatosi ham roʻyxatda yoʻq narsani taklif qila olmaydi. Oldindan belgilash skanerning `preselected` qoidasi boʻyicha.
- Yuboriladigani: papka va ilova nomi, hajm, sana, holat. Fayl nomi va mazmuni yuborilmaydi: fayl oʻrniga turi va papkasi ketadi, izohdagi ism `Phrase.withoutNames` bilan yashiriladi. Uy papkasi `~`. Koʻp qator boʻlsa mayda qismi yigʻiladi (`MacFacts.most`).
- AI agentlar boʻlimidan turi va Cubeam qoʻygan nom ketadi ("Claude Code: dokon", model nomi). Qator bitta fayl boʻlsa (`.agent`, masalan `.gguf`), uning nomi kesib tashlanadi. Suhbatlarning mazmuni yuborilmaydi.
- Bir papka ikki qatorda turishi mumkin (kesh va ilova qoldigʻi). Rejada bir marta sanaladi, birinchi tilga olingan qadamda.
- Bir xil fayllar rejadan oʻchirilmaydi, faqat oʻz boʻlimi ochiladi: oxirgi nusxani saqlash tekshiruvi oʻsha yerda.
- Kalit: `Vault`, Keychain (nomi bundle id boʻyicha, sinov nusxasi oʻzinikini saqlaydi), iCloud bilan sinxronlanmaydi. Faqat soʻrov yuborilayotganda oʻqiladi, faqat oʻz egasining manziliga ketadi (yoʻnaltirish rad etiladi), jurnalga va sozlamaga yozilmaydi. Sinovda (`CHINNI_SANDBOX`, `CHINNI_AI_URL`) haqiqiy Keychainʼga tegilmaydi.
- Narx taxminiy: yuborishdan oldin harflardan, javobdan keyin provayder aytgan token sonidan (`Spending`, oylik jami `ai.spent`). Model va narxlar `AIProvider.models` da, 2026-12-25 da rasmiy hujjatlardan olingan. Yangi versiyadan oldin tekshir.
- Yangi provayder: `AIProvider` ga holat, `AIWire` ga soʻrov va hodisalarni oʻqish. Qolgan qismi bilmaydi.
- Claude Opus va Sonnet soʻrovida server tomondagi zaxira model yoqilgan: soʻrov rad etilsa, boshqa Claude modeli davom ettiradi (`AIEvent.restart`).
- AIʼga beriladigan yoʻriqnoma va sxema `AIRules.swift` da, tarjima qilinmaydi. `goal_gb` oxirida boʻlishi kerak boʻlgan boʻsh joy: "yana 20 GB boʻshat" degani hozirgi boʻsh joy + 20.
- Sinash (DEBUG): `scripts/pretend-ai.py 8787`, keyin `CHINNI_AI_URL=http://127.0.0.1:8787 CHINNI_AI=claude|openai|gemini CHINNI_SANDBOX=/yoʻl CHINNI_WALK=assistant:connect|ask|typed|review|send|plan|picked|done|keys`. `CHINNI_TIMES=150` sandbox hajmlarini kattalashtiradi, `CHINNI_VITALS=busy` uydirma yuklama beradi. `CHINNI_AI_URL` faqat localhostʼni qabul qiladi.

## Musiqa (`Sources/ChinniCore/Music.swift`, `Sources/Chinni/Music.swift`)
- Bitta asar (`Resources/Music/Cubeam.m4a`, 72 takt, 112,5 zarb, 153,6 soniya), unda butun tozalash bor. Asar oʻzgartirilmaydi, faqat qayeri chalinishi tanlanadi. Manbasi va yigʻish yoʻli loyiha fayllarida: `musiqa/manba`.
- Qaysi payt qaysi taktlar (`MusicWalk`): tinch 4–12, tekshirish 12–16, Savatga koʻchirish 20–36, "Savatda, joyi hali boʻshamagan" 36–44, Savatdan oʻchirish 48–63, joy boʻshaganda 64–72. Har kuchli qism va yorugʻ oxir oldida uchta koʻtariluvchi nota bor (19,5, 47,5, 63,5): oʻtish shu orqali, notalar doim oxirigacha chalinadi va oʻsha paytda nima toʻgʻri boʻlsa, oʻshanga tushadi.
- Yorugʻ oxir faqat macOS koʻproq boʻsh joy sanaganda, bir tozalashga bir marta: pleyerga payt har oʻzgarishda bir marta aytiladi (`follow`), balandlik alohida (`play`). Har ikki soniyada qayta aytilsa, oxir qayta-qayta boshlanadi. Sahifadan tez chiqib ketilsa ham yoʻqolmaydi, oxirida oʻzi tinch qismga oqib oʻtadi (faylning boshida uning aks-sadosi bor).
- Chalinadi (`Music`): yoqilgan, Cubeam oldinda va oynasi koʻrinib turibdi, boshqa dastur ovoz chiqarmayapti yoki mikrofonni ishlatmayapti (`Loudspeaker.others`, ruxsat kerak emas), Mac ovozi oʻchiq emas, VoiceOver yoqilmagan. Bir daqiqa hech narsaga tegilmasa va ilovada hech narsa oʻzgarmasa ham tinadi (ish ketayotgan boʻlmasa): ovoz chiqib tursa, macOS uxlamaydi. Tanishtiruv sahifasida yoʻq, chunki oʻchirish tugmasi u yerda koʻrinmaydi.
- Oʻchirish: "Umumiy"ning burchagidagi karnay, Sozlamalar → Asosiy (balandligi ham), "Koʻrinish" menyusi. Kalitlar `music.off`, `music.level`.
- Xotira uchun fayl butunligicha ochilmaydi (59 MB boʻlardi): `MusicReader` 133 ms lik boʻlaklarni oʻqiydi, ikki joy ustma-ust tushganda ikkinchi oʻqigich ishlaydi. `AVAudioPlayerNode` ning oʻz aylantirishi ishlatilmaydi: AAC chetida jimlik bor.
- Kuchli qismlar 5 dB, yorugʻ oxir 4 dB pasaytirilgan (`MusicWalk.level`), aks holda ular tinch qismdan 12 dB baland.
- Sinash (DEBUG): debug yigʻma musiqa chalmaydi. `CHINNI_MUSIC=mute` hammasini yuritadi, lekin ovoz chiqmaydi, oʻtishlarni stderr ga yozadi. `CHINNI_MUSIC_FILE=/yoʻl.wav swift test --filter MusicTests` bitta tozalash qanday eshitilishini faylga yozadi. Ovoz bilan sinash faqat foydalanuvchining oʻzi soʻraganda (`CHINNI_FRONT=1`).

## Fikr bildirish (`Feedback`, `FeedbackSheet`, `bot/`)
- Yoʻl: oyna → `bot/worker.js` (Cloudflare Worker) → bot → muallifning Telegrami. Odamga Telegram shart emas va ismi koʻrinmaydi. Javob olmoqchi boʻlsa, "Telegramda davom etish" botni `?start=` belgisi bilan ochadi, shundan keyin suhbat ikki tomonga yuradi.
- Bot havolasida tayyor matn ochib boʻlmaydi (Telegram hujjatida faqat `start` bor, 64 belgigacha), shuning uchun matnni ilovaning oʻzi yuboradi.
- Oynadagi karta xabarning oʻzi: sarlavha, matn va Mac haqidagi qatorlar. Bulardan boshqa hech narsa qoʻshilmasin (`User-Agent` ham umumiy). Mac haqidagi qatorlarni belgidan chiqarsa boʻladi.
- Bot kaliti faqat Cloudflareʼning maxfiy sozlamasida. Ilovada faqat Worker manzili: `Info.plist` dagi `ChinniFeedback`. U boʻsh boʻlsa, tugma ham, menyu ham koʻrinmaydi.
- Worker hech narsa saqlamaydi va jurnalga yozmaydi. Kimga javob berish xabarning birinchi qatoridan oʻqiladi (`Aziz · #u42`), shuning uchun ilovadan kelgan matnning birinchi qatori faqat `#chinni <tur>` boʻla oladi. Bu shart ikkala tomonda ham bor, `FeedbackTests` solishtiradi.
- Cheklov: bir manzildan daqiqada 5 ta, hammasi birga 30 ta (`wrangler.jsonc`).
- Joylash: `node bot/setup.mjs` (kalit almashtirish ham shu). Faqat `worker.js` oʻzgarsa, `bot/` ichida `npx wrangler@4 deploy` yetadi: kalitlar Cloudflareʼda qoladi, `setup.mjs` esa yangi `HOOK_SECRET` yaratib, berilgan javob havolalarini bekor qiladi. Botning nomi, tavsifi va rasmi `profile.mjs` va `avatar.jpg` da. Sinash: `node --test bot/*.test.mjs`; `node bot/pretend.mjs 8788`, keyin `CHINNI_FEEDBACK_URL=http://127.0.0.1:8788 CHINNI_WALK=home:intro CHINNI_FEEDBACK=open|typed|bare|long|send`.

## Toʻliq disk ruxsati (`Sources/ChinniCore/FullAccess.swift`)
- macOSʼdan soʻrab boʻlmaydi, faqat ruxsatsiz ochilmaydigan joylarni ochib koʻrish mumkin. Bitta joyga tayanma: `~/Library/Application Support/com.apple.TCC` macOS 27.3 da yoʻq boʻlib chiqdi. "Topilmadi" (`ENOENT`) rad javobi emas, faqat `EPERM`/`EACCES` rad javobi.
- Hech qaysi joy boʻlmasa `.unknown`: odam bezovta qilinmaydi, lekin savol chiqaradigan papkalar ham kezilmaydi.
- Ruxsat bor-yoʻqligini oʻrnatilgan nusxadan bilish: `OwnName` orqali `--trash-size` (Savat oʻqilsa, ruxsat bor). tccd jurnalida `authValue=2` ruxsat, `0` rad.
- Yon menyudagi yozuv (`AccessNote`) ikki holatli: "Ruxsat berish" sozlamani ochadi. Odam sozlamaga borib kelgan (`access.asked`), ruxsat esa hali koʻrinmasa, "Nima qilay?" ikki qadamni (`AccessSteps`) koʻrsatadi, chunki eski imzoga berilgan ruxsatni faqat roʻyxatdan olib, qayta qoʻshish yangilaydi.
- Ruxsatni kutish bitta joyda (`AppModel.waitForAccess`): faqat oyna koʻrinib turganda, 2 soniyadan 1 daqiqagacha siyraklashib.
- GitHub Macʼlarida macOS himoyasi (SIP) oʻchiq: papka savollari chiqmaydi, ruxsat esa "berilgan" koʻrinadi. Ruxsatsiz holatni u yerda faqat uchala joyni (`FullAccess` ochib koʻradigan) fayl huquqi bilan yopib koʻrsa boʻladi. Shunday sinalgan (0.11.2, macOS 27.0, ruscha, 2026-12-27): `~/.Trash` roʻyxati yopiq boʻlsa ham tozalash, "Qaytarish" va butunlay oʻchirish ishladi. Papka savollarining oʻzi faqat odamning Macʼida koʻrinadi.
- Sinash (DEBUG, faqat sandbox bilan): `CHINNI_ACCESS=/fayl`, fayl paydo boʻlishi bilan ruxsat "berilgan" boʻladi. `--diary` ham `CHINNI_SANDBOX` ni tushunadi.

## Sinov nusxasi orqada turadi (`Sources/Chinni/StayBehind.swift`)
- Har qanday debug yigʻma faollashmaydi, klaviaturani olmaydi, oynalari hamma oynaning ostida turadi. `screencapture -l<oyna>` ularni baribir oladi. Oyna raqamini izlayotganda qatlam (`kCGWindowLayer`) 0 emas, -1. Qoʻlda sinash uchun: `CHINNI_FRONT=1`.
- Himoya oynaning oʻzida emas, hamma oyna oʻtadigan joyda: `NSApplication` va `NSWindow` ning umumiy usullari. Yangi oyna yoki panelga hech narsa qoʻshish shart emas. Qatlamlari:
  - ilova turi `.prohibited`, menyu qatori dasturi ham (`.accessory` boʻlganda macOS uni oldinga chiqargan);
  - orqadagi ilova klaviaturani faqat `_stealKeyFocusWithOptions:` orqali oladi, u boʻsh qilingan, `.nonactivatingPanel` belgisi ham olib tashlanadi;
  - Finder, brauzer, tizim sozlamalari va fayl tanlash oynasi ochilmaydi, faqat stderr ga yoziladi;
  - shunda ham oyna klaviaturani olsa yoki shu usullardan biri macOSʼda yoʻq boʻlsa, nusxa darhol yopiladi (kod 86).
- `StayBehindTests` (`swift test` ichida): `Chinni --stay-behind` sakkiz turdagi koʻrinmas oynani ochib, oldinga chiqishga va klaviaturani olishga urinadi. macOSʼning oʻz yozuvi: `log show`, WindowServer, `frontmostProcess` va `keyThief`.
- Bu himoya faqat ilovaning oʻzida bor. Alohida sinov dasturi oyna ochmaydi: 2026-12-26 da shunday dastur oldinga chiqib ketgan. Surat va sinov faqat ilovaning debug yigʻmasi bilan.
- `.app` boʻlsa `build-app.sh` (`CONFIG=debug`) `LSBackgroundOnly` ham qoʻyadi: aks holda macOS ilovani birinchi qatoridan oldin oldinga chiqaradi.
- Release yigʻma va eski versiyalar odatdagidek oldinga chiqadi. Yangilanish sinovi shunday: avval foydalanuvchidan vaqt soʻra.
- Yigʻish xato bersa, eski nusxani ishga tushirma: skriptda yigʻishdan keyin toʻxtash boʻlsin.

## Tozalash va oʻchirishning borishi (`Sources/ChinniCore/EraseProgress.swift`)
- Savatga koʻchirish ham, Savatdan oʻchirish ham bitta `EraseMeter` dan foydalanadi (`SectionModel.meter`), ekrani ham bitta (`WorkProgress`). Koʻchirish narsama-narsa sanaladi, oʻchirish fayl-fayl. Toʻxtatish faqat `meter.stop()` orqali, `Task.cancel()` emas.
- `Eraser` `removefile` bilan oʻchiradi. Katta papkaning ichki papkalari `Readers.most` ta oqimga boʻlinadi (`parts`: bir-birining ichida emas, havola va boshqa diskka oʻtmaydi), oxirida qolgani bitta chaqiruv bilan ketadi va xatoni faqat shu aytadi. Oʻlchov (M1 Pro, 53 ming mayda fayl): 1 oqim 3,0 s va 9,3 J, 4 oqim 1,3–1,6 s va 11–11,6 J, 6 oqim foyda bermaydi. Har fayldan keyin `EraseMeter` ga xabar beradi. Boshqa nomi (hard link) bor fayl sanalmaydi: joyi boʻshamaydi.
- Narsa toʻliq faqat oʻchib boʻlgach sanaladi, chiziq ishdan oldinga oʻtib ketmaydi.
- "Töxtatiş" hozirgi narsani oxirigacha oʻchiradi: yarmi oʻchgan papka Savatda butundek koʻrinmasin.
- Qolgan vaqt (`EraseGuess`) taxmin bir necha soniya barqaror tursagina chiqadi.
- "Böş joy" macOS hisobidan olinadi va faqat koʻpaygan boʻlsa yoziladi. Boshqa dasturlar ham shu paytda yozadi, shuning uchun oʻchirilgan hajmga teng chiqmasligi mumkin. Hisob kechiksa, 3,6 soniyagacha kutiladi. "Böşadi" (va musiqaning yorugʻ oxiri) faqat oʻchirilganning kamida yarmi qoʻshilganda (`Outcome.hasMadeRoom`), aks holda macOS bu joyni hali sanamagani aytiladi.

## Qaytarish (`Remover.putBack`, `AppModel.putBack`)
- Faqat shu ishga tushishda, natija sahifasi turganda: `Removed.moves` har fayl qayerdan qayerga koʻchganini xotirada saqlaydi. Bitta narsaning hamma boʻlagi qaytadi yoki hech biri. Joyida biror narsa boʻlsa (`placeTaken`), ustiga yozilmaydi.
- Worktree qaytganda ishlashi uchun gitʼdagi yozuvi Savatga koʻchirishda emas, natija sahifasi yopilganda oʻchiriladi (`settle`: "Tayyor", qayta tekshirish, Savatdan oʻchirish, ilovadan chiqish). `git worktree remove` oʻsha yoʻldagi papkani butunlay oʻchirib yuborishi mumkin, shuning uchun u yerda hech narsa yoʻqligi avval tekshiriladi. Ilova qulasa, yozuv qoladi, uni gitʼning oʻzi keyin tozalaydi.
- Roʻyxatlar tozalashdan oldingi nusxasidan tiklanadi (`Before`). Shu orada qayta tekshirilgan boʻlimga tegilmaydi.

## Savatda kutayotganlar (`Sources/ChinniCore/TrashLedger.swift`, `AppModel.waiting`)
- Natija sahifasi yopilganda Savatda qolgan narsalar `Application Support/<id>/trash.json` ga yoziladi va boʻshatilguncha "Umumiy"da turadi. Sahifa ochiq paytda ilova yopilsa ham yoʻqolmaydi: roʻyxat har tozalashdan keyin darhol saqlanadi.
- Har faylning belgisi bor (`FileMark`: inode va tugʻilgan vaqti). Savatda oʻsha nom bilan boshqa fayl turgan boʻlsa, u bizniki emas: koʻrsatilmaydi, oʻchirilmaydi, qaytarilmaydi. Qurilma raqami yozilmaydi, u qayta yoqilganda oʻzgaradi.
- Faqat oʻz koʻzi bilan koʻrgani koʻrsatiladi (`isThere`): disk ruxsati boʻlmasa, Savat boʻshatilgan-boʻshatilmaganini bilib boʻlmaydi, shunda hech narsa deyilmaydi.
- Muzlatgich loyihalari bu roʻyxatga kirmaydi: ularni oʻchirishdan oldin muzlatilgan nusxa oʻqib chiqiladi, bu muzlatgichning ishi.
- Bir papka ikki marta tozalangan boʻlsa, bitta qator boʻladi (`merged`).

## Oxirgi natijalar (`Sources/ChinniCore/LastLook.swift`, `AppModel.openLooks`)
- Har boʻlim oʻqilganda, tozalanganda va qaytarilganda roʻyxati `Application Support/<id>/looks/<boʻlim>` ga yoziladi (faqat shu Macda). Ochilganda uch kundan eski yoki boshqa versiyaniki olinmaydi (matnlar versiyaga bogʻliq).
- Odamning oʻz fayli (katta fayl, bir xil fayl) faqat oʻsha faylning oʻzi boʻlsa qaytadi: almashtirilgan yoki yozilgan boʻlsa roʻyxatdan tushadi. Qolganini oʻchirish paytida `Remover` baribir qayta tekshiradi.
- `readAt` = roʻyxat bor, `read` = shu ishga tushishda oʻqilgan. Qidiruv va yordamchi `read` ga qaraydi, shuning uchun eski roʻyxatga ishonmay oʻzi oʻqib chiqadi.
- `filling`: qaysi boʻlimni hozir kim oʻqiyapti. Bir boʻlim ikki marta baravar oʻqilmaydi: ikkinchisi birinchisini kutadi.

## Roʻyxat tartibi va tasdiqlash (`Sources/ChinniCore/ListOrder.swift`, `Sources/Chinni/ResultsView.swift`)
- `ListOrder`: hajm, sana, nom. Tartib belgilarga tegmaydi, vaqtincha fayl oʻz loyiha nusxasi ostida qoladi, sanasi nomaʼlum narsa "eskisi oldin"da oxirida turadi. Tanlov `order.<boʻlim>` kalitida. Katta fayllarning turi (`FileSort`) faqat nom oxiridan aniqlanadi, fayl ochilmaydi.
- `ConfirmSheet.parts`: "Umumiy"da boʻlimlar, ilovalarda har ilova qoldiqlari bilan, qolganida roʻyxat guruhlari. Oynada belgi olinsa, roʻyxatdagi belgi ham olinadi; qator oynada qoladi, qaytarib belgilasa boʻladi. Ikki roʻyxatda belgilangan narsa bitta qator, belgisi ikkalasida birga oʻzgaradi (`twins`).
- `InstalledApp.opened`: macOS bilgan oxirgi ochilish sanasi (`kMDItemLastUsedDate`). Yoʻq boʻlsa hech narsa yozilmaydi: papka sanasi ochilganini bildirmaydi.

## Belgilar (`Sources/ChinniCore/Ticks.swift`)
- Tekshiruv natijasi `renew` orqali koʻrsatiladi, `show` orqali emas: `show` hammasini boshidan belgilaydi. Qoʻlda belgilangan narsaning xulosasi yomonlashgan yoki izohi oʻzgargan boʻlsa, belgi olinadi (`Remover` dagi qoida bilan bir xil).

## Oynani yopish va chiqish (`Sources/Chinni/Leaving.swift`)
- Fayllarga tegadigan har qanday ish `beginWork()` bilan boshlanib `endWork()` bilan tugaydi. `working` nol boʻlmaguncha ilova chiqmaydi: shu ikkisisiz yozilgan yangi ish oyna yopilganda yarmida uziladi.
- Ish yoʻq paytda oyna yopilsa, ilova ham yopiladi (avvalgidek). Ish ketayotgan boʻlsa, oynasiz davom etadi va Dockʼda qoladi. Dock bosilsa `ChinniApp` dagi `.task` yana ishga tushadi, shuning uchun undagi hammasi ikki marta chaqirishga chidashi kerak.
- Chiqishda savol (`NSAlert`, chunki oyna yopiq boʻlishi mumkin). "Tugatib" va "toʻxtatib" ilovani yashiradi, `whenFree` ish tugagach yopadi. Odam ilovani qaytarsa, `whenFree` bekor boʻladi.
- Mac oʻchirilayotgan yoki hisobdan chiqilayotgan boʻlsa (`kAEQuitReason`), savolsiz `stopWork()`: hozirgi narsa tugatiladi, keyin javob beriladi.
- Toʻxtatish hech qachon `Task.cancel()` bilan qilinmaydi: `try? await Task.sleep` lar darhol qaytib, bosh oqim boʻsh aylanadi. `meter.wasStopped` keyingi narsadan oldin koʻriladi.

## Ilova menyusi (`Sources/Chinni/MenuWords.swift`)
- macOS oʻzi qoʻshadigan menyularni (Tahrir, Yashirish, Chiqish, oyna oʻlchamlari) Mac tilida beradi, oʻzbekchasi esa umuman yoʻq. `MenuWords` ularni Cubeam tiliga oʻgiradi: `action` boʻyicha yoki AppKitʼning oʻz soʻzi (`MenuCommands`) boʻyicha topadi. macOS yangi band qoʻshsa yoki nomini almashtirsa, qayta yuradi.
- "Xizmatlar" ichidagi bandlar boshqa dasturlarniki, ularga tegilmaydi. Cubeam haqidagi oyna va fayl tanlash oynasi ham macOSʼniki.
- `Settings` sahnasi oʻzining "Settings…" bandini qoʻshadi, shuning uchun unda `.commandsRemoved()` turadi.
- ⌘1 dan boshlab boʻlimlar, qidiruv ⌘F, yordamchi ⌘K, oynani yopish ⌘W. "Tozalash…" (⌘⏎) ekrandagi katta tugmaning oʻzi: `CleanButton` oʻzini `CleanCommand.Key` orqali `AppModel.cleaning` ga beradi, bosib boʻlmasa band ham oʻchiq. Yangi roʻyxatning katta tugmasi shu tugma boʻlsin.
- SwiftUI oʻz bandlarini faqat menyu ochilayotganda yangilaydi. Sinash: `CHINNI_MENU=1`.

## Yon panel
- `Section` ekran, qator esa `Section.row`: katta va bir xil fayllar, xarita va tarix bitta qatorda (`pair`). Bir xil fayllar "Katta fayllar" kubining bitta boʻlagi, tarixga disk sahifasidan oʻtiladi. Boshqa joydan har doim ekranning oʻziga havola beriladi (`current = .history`). Qatorga bosilsa, oxirgi koʻrilgan ekrani ochiladi. Yordamchining oʻz qatori bor.
- Xarita va tarixdan boʻlimga `AppModel.open(_:at:)` bilan oʻtiladi: roʻyxat ochiq turadi va oʻsha papkadagi narsalar tepada alohida guruh (`SectionModel.spot`), ilovalarda ilovaning oʻzi tepada. U yerda narsa topilmasa, sarlavha ostida shuni aytadi (`missed`). Boʻlimdan chiqilsa, odatdagi tartib qaytadi. Avval tartib, keyin `current` oʻzgaradi: sahifa chiqib kelayotganda tartibi oʻzgargan roʻyxat eskisini koʻrsatib qoladi.
- "Dasturchilar uchun" qatorlari `DeveloperScanner.isUsed` bitta belgi topsa ham chiqadi: ortiqcha qator zarar qilmaydi, yetishmagani esa diskni toʻldirgan narsani yashiradi. Odam Koʻrinish menyusida yoki sozlamalarda oʻzgartirsa, `developer.shown` yoziladi va panel ham shunga qaraydi. Yashirilgan boʻlim "Umumiy" va qidiruvda ham oʻqilmaydi (`AppModel.parts`).
- "Umumiy"dagi katta son `safeParts` da belgilangan hajmlar yigʻindisi, qatorlar ham shu hajmni koʻrsatadi. Topilgan jami hajm izohda.
- Eng kichik oyna 980x660. Qatorlar joy yetmasa 34 dan 26 pt gacha zichlashadi. Yangi boʻlim yoki yozuv qoʻshilsa, shu oʻlchamda eng uzun yozuv bilan koʻr: `CHINNI_SIZE=980x660 CHINNI_LANG=ru … Chinni -access.asked YES`. Sigʻmagan panel ilgari tozalash tugmasini oynadan pastga surib yuborgan edi.

## Birinchi ochilish, sozlamalar, klaviatura, boʻsh sahifalar
- Ochilish sahifasi (`Welcome.swift`) faqat Cubeamʼni shu Macʼda hech kim ochmagan boʻlsa chiqadi: `LanguageChoice.apply` ning oxirgi holati `welcome.due` ni yozadi, birinchi javob oʻchiradi. Eski foydalanuvchi uni Yordam menyusidan ochadi. Boshqa joyga olib boradigan har qanday havola (`current`) uni yopadi. Sinash: `CHINNI_WALK=welcome`.
- Sozlamalar (`SettingsView.swift`, ⌘,) `UserDefaults` dagi oʻsha kalitlarni oʻqiydi va yozadi, oʻz nusxasi yoʻq. Yangi sozlama shu yerga ham qoʻshiladi: bitta qator, belgi, ikki-uch soʻzli nom va oʻng tomonda holati. Yoqilgani moviy katakcha, oʻchigani kulrang (`SettingTile`). Nima qilishi gap bilan emas, kichik rasm bilan koʻrsatiladi (`Scene`, `BesidePicker`), toʻliq izoh sichqoncha ostida (`help`). Izoh yozib toʻldirma: birinchi koʻrinishi shuning uchun rad etilgan. Panel ishlab turganda oʻz nusxasini ushlaydi: undagi narsa oʻzgarsa, `BarControl.tellChanged()` chaqir, panel `readSettings()` qiladi. Kirishda ochilishni bu yerdan yoqish yoki oʻchirish (`setLoginHere`) avval panelni yopadi, keyin roʻyxatga oladi, sababi "Menyu qatori" boʻlimida. Paketsiz sinov nusxasi ham `uz.chinni.app` nomi bilan yuradi, shuning uchun `BarControl.running` unda boʻsh: aks holda sozlamadagi tugma odamning oʻz menyu qatorini yopadi. Sinash: `CHINNI_SETTINGS=general|bar|notices|assistant`.
- Koʻrinish (`LookChoice.swift`, kalit `look`: `mac`, `light`, `dark`): asosiy ilovada `NSApp.appearance`, birinchi oyna chizilishidan oldin qoʻyiladi. Panel boshqa jarayon, u `BarControl.changed` xabaridan keyin faqat oʻz oynasiga (`BarPanel.wear`) qoʻyadi: `NSApp` ga qoʻyilsa, menyu qatoridagi belgi ham oʻzgarib, qator fonida koʻrinmay qolishi mumkin.
- Boʻsh maydondagi namuna yozuv: `.hint(…)` va `prompt: .noPrompt`. macOS `prompt` ga berilgan rangni eʼtiborsiz qoldiradi, oʻzi esa oq fonda koʻrinmaydigan qilib chizadi. Oʻchiq tugma matni `.off`, shaffoflik bilan emas.
- Klaviatura (`KeyWalk`): har roʻyxat qatorlarini (`KeyRow`) va bosilganda nima boʻlishini beradi. ↑↓ yuradi, Return belgilaydi, probel faylni ochmasdan koʻrsatadi (`look`; koʻrsatib boʻlmasa u ham belgilaydi), → ← ichini ochadi. Belgi birinchi tugmagacha koʻrinmaydi. Qidiruvda ↓ matndan roʻyxatga tushiradi, birinchi qatordan ↑ matnga qaytaradi. Yangi qator turi `RowBackground(hovering:id:)` yoki `KeyMark` olsin. Tozalash ⌘⏎ bilan: oddiy ⏎ ikki marta bosilsa, tasdiqdan ham oʻtib ketardi. Sinash: `CHINNI_KEYS=down,down,space`.
- Boʻsh sahifa (`EmptyResult`) keyingi foydali boʻlimga olib boradi (`Section.next`). Tekshirish xato bersa, qayta tekshirish taklif qilinadi.
- Tozalangandan keyin asosiy tugma "Tayyor". Qaytarib boʻlmaydigan amal hech qachon asosiy tugma rangida turmaydi.

## Nurli kub (`Sources/Chinni/Cube`)
"Umumiy" sahifasining oʻzi. Yon menyu bu yerda yoʻq, boʻlimlarga kub boʻlaklari olib kiradi. Tanishtiruv sahifasida ham shu kub: oʻng tomonga suriladi (`CubeFacts.greeting`, `CubeBody.aside`), nuri namuna, raqami yoʻq.
- `CubeFigures`: `AppModel` dan `CubeFacts` yasaydi (qaysi boʻlakda qancha nur, disk qanchalik toʻla, Savatda qancha kutyapti) va `CubeStage` ni aytadi. Nomlar ostidagi raqamlar ham shu yerda.
- `CubeBody`: harakat (ochilish, tushish, nafas, aylanish) va qaysi boʻlak bosilgani. Ekranga bogʻliq emas. `CubeCamera` nomlarning joyini ham beradi.
- `CubeRenderer`, `CubeShader`: chizish. Hamma narsa bitta toʻrning nusxalari. Shader ilova ochilganda yigʻiladi. `CubeView` kadrni soʻraydi: qimirlaganda 60, tinch turganda 10, 25 soniyadan keyin va oyna koʻrinmaganda 0.
- `CubeHome`: sarlavha, nomlar, tugmalar.
- Kadr (`nextDrawable`) alohida navbatda soʻraladi (`NextPicture`), kelganda chiziladi: macOS uni bir soniyagacha ushlab turishi mumkin. Faqat oyna oʻlchami oʻzgarayotganda asosiy oqimda olinadi.
- Qaysi belgi: `PictureSource` (`ChinniCore/Vitals/ProgramPicture.swift`) joylarni tartib bilan aytadi: dasturning oʻz paketi, shu vositaning ilovasi (Claude Code uchun Claude), oxirida belgi (`symbol`). Belgisi yoʻq paketga macOS oq kvadrat beradi, u rasmi solishtirib tashlab ketiladi: `Info.plist` ga ishonib boʻlmaydi. Yangi vosita qoʻshsang (`Tool`), `symbol` ini ham ber. Tekshiruv: `everyProgramHasItsOwnPicture`.
- `AppPicture`: ilova belgisi bir marta kichik rasmga aylantiriladi va eslab qolinadi. `NSImage` ni toʻgʻridan-toʻgʻri qoʻyma: har chizishda rangi qayta hisoblanadi.

Maʼnosi oʻzgarmaydi: nur faqat belgilangan narsa; katta fayllar bitta nur, belgilangan sari yorugʻroq, asosiy raqamga oʻzi qoʻshilmaydi; disk ostidagi nur joy rostdan boʻshaguncha turadi (`trashSize`). "Boʻshadi" faqat macOS koʻproq boʻsh joy sanaganda aytiladi.
Tozalash paytida roʻyxatlar oxirida oʻzgaradi, shuning uchun allaqachon Savatga oʻtganlar `AppModel.leaving` da turadi, sekundiga koʻpi bilan 8 marta yangilanadi.
Oʻlchov (M1 Pro, 1120×740): tinch turganda protsessorning bitta yadrosidan 2–3 %, grafikadan 2–3 %; harakatda 10–13 % va 17–19 %; uxlaganda va yopiq oynada nol. Yangi effekt qoʻshsangiz, shu raqamlarni qayta oʻlchang.

### Ichki sahifalar: kub ichida kub
Boʻlak ochilganda u oldinga chiqib, sabablari boʻyicha yana kubga boʻlinadi. Bitta `CubeView` hamma sahifada bir xil, faqat atrofidagi soʻzlar almashadi (`CubeRoom`).
- `Reason` (`ChinniCore/Reasons.swift`): narsa nega ketishi mumkinligi, nomi va izohi. Boʻlimda koʻpi bilan toʻrtta sabab. Sababi yoʻq narsa "Qolgani" boʻladi: oddiy tosh ustun, nuri va belgisi yoʻq.
- Yangi sabablar ehtiyotkor: "Ekran va Zoom yozuvlari" faqat macOS yoki Zoomʼning oʻz nomi bilan, "Oʻrnatuvchi fayllar" faqat oʻrnatish fayli. Ikkalasi ham `.review`, hech qachon oldindan belgilanmaydi (`ReasonTests`).
- `InsideModel`: nima ochiq (`list`), roʻyxat qanday boʻlingan (`way`: sababi, turi, eskiligi), qidiruv. `facts` kubga, `names` soʻzlarga, `rows` roʻyxatga beradi. Qatorlar faqat biror narsa oʻzgarganda qayta yigʻiladi.
- Ochiq roʻyxat `InsideView` ga `CubeRoom` dan beriladi. Uni ichkarida oʻqisang, `current` bilan birga oʻzgarganda sahifa eskicha qolib, kub chetga ketib qoladi (shunday boʻlgan).
- `InsideBody`: boʻlaklarning joyi, ochilishi va nomlarning oʻrni. Chap va oʻng har doim bir xil: `Chinni --inside` 370 dan ortiq holatni toʻrt xil oynada tekshiradi, `InsideTests` shuni yurgizadi. Boʻlaklar yoki sarlavha joyini oʻzgartirsang, avval shuni yurgiz.
- Muzlatgichda muz oldinda turadi, shuning uchun ikkala sabab ham joyida qoladi, biri boʻsh boʻlsa ham.
- Sinash: `CHINNI_WALK=<boʻlim>:look|results|clean|done|erase|emptied`, `CHINNI_LIST=all|rest|ice|<sabab>`, `CHINNI_WAY=kind|age|reason`, `CHINNI_QUERY`, `CHINNI_CONFIRM` (tasdiq oynasi), `CHINNI_TIMES=60` (hajmlarni kattalashtiradi).
- Oʻlchov (M1 Pro, 1120×740, debug): tinch turganda 1,2–1,3 % va grafikadan 1,6–2,4 %, uxlaganda nol. 20 000 qatorli roʻyxat odatdagi aylantirishda kadr tashlamaydi.

### Disk tarixi, qidiruv va yordamchi ham shu xonada
- `CubePage` qaysi sahifa ochiqligini, `AppModel.stand` kub qayerda turishini aytadi: `middle` oʻrtada, `aside` savol yonida katta, `beside` roʻyxat yonida kichik. `CubeRoom` faqat atrofidagi soʻzlarni almashtiradi.
- Javob kubda koʻrinadi (`AppModel.light(_:by:_:)`): faqat topilgan yoki rejaga kirgan narsa yotgan boʻlaklar yonadi, disk ostidagi nur esa belgilangan hajm. Yordamchi oʻylayotganda yuborilgan boʻlaklar navbat bilan yonadi.
- `CubeWork`: gapdan boshlangan tozalashning hamma bosqichi (Savatga koʻchirish, "Butunlay öçirilsinmi?", joy boʻshadi, qaytarish). Qidiruv va yordamchi uchun bitta. `CleanFoot`: roʻyxat ostidagi bitta tugma.
- Qidiruv maydoni boʻsh sahifada ham, natijada ham bitta koʻrinish: ikkita qilinsa, yozayotganda klaviatura yoʻqoladi.
- Kub boʻlaklarini bosish faqat bosh sahifada va boʻlim ichida ishlaydi (`CubeRoom.known`).

### Tuzoqlar
- Sirt juda tor egilgan joyda bitta nuqta yaltirab ketadi: `boxFragment` egilishga qarab sirtni xiralashtiradi.
- Belgi rasmi shart ichida oʻqilsa, chetida ingichka chiziq chiqadi: oʻzgarish tezligi (`dfdx`) shartdan oldin olinadi.
- Kub `NSView`, sichqonchani oʻzi ushlaydi (`CubeCanvas.mouseDown`). Ustidagi nomlar esa SwiftUI tugmalari, VoiceOver shularni oʻqiydi.

## Tuzoqlar
- Yigʻilgan `Chinni` dasturini `.app` siz ishga tushirsang, id si `uz.chinni.app` boʻladi va odamning haqiqiy sozlamalariga yozadi. Oʻz id si bor paketda ishlat.
- `sample` ulanganda dasturni oʻzi 0,6 soniyacha toʻxtatadi: bu qotish ilovaniki emas.
- macOS 27 da asosiy ilova yopilsa ham, menyu qatori ishlab tursa, Dockʼda nuqta bilan qolishi mumkin. U yerdan "Majburan yopish" panelni ham toʻxtatadi, asosiy ilova ochilganda panel qaytadi.
- Ilova koʻchirilsa, launchd uni eski joydan ochmoqchi boʻladi (`EX_CONFIG`), holati esa `enabled` koʻrinadi. Qayta `register` yetmaydi, avval `unregister` kerak: `Watch.registerIfMoved`.
- Bloklovchi ishni `DispatchQueue` ga berib Swift task ichida kutma: testlar qotib qolgan. `BulkMeasure` oddiy `Thread` ishlatadi.
- `resolvingSymlinksInPath` `/private` ni yashiradi, yoʻl solishtirish buziladi. `Workspace.real` ishlat.
- `/usr/bin/git` dasturchi vositalari yoʻq Macʼda oʻrnatish oynasini ochadi. `Git.locate` uni ishlatmaydi.
- Oyna yopilib qolsa kub chizilmaydi (batareya uchun). Sinov nusxasi butunlay boshqa oynalar ostida boʻlsa, `drawsWhenCovered` ham yordam bermaydi: macOS kadr bermaydi va suratda kub yoʻq. Bu xato emas, oynaning bir cheti koʻrinib tursin (`defaults write <id> "NSWindow Frame main" "608 100 1120 740 0 0 1728 1084 "`).
- `build-app.sh` keychainʼda bitta Developer ID boʻlsa oʻshani oladi (`CHINNI_SIGN_IDENTITY` bilan almashtiriladi, `CONFIG=debug` da mahalliy imzo).
- Apple Archiveʼning xattr va ACL funksiyalari Swiftʼda faqat `__` bilan boshlangan nomda koʻrinadi (`__AAEntryXATBlob…`), kutubxona `Package.swift` da qoʻlda ulanadi.
- Sandboxni sinov uchun `cp -c` bilan nusxalama: klon fayllarning "boʻshaydigan" hajmi nol, skanerlar ularni koʻrmaydi. `cp -Rp` ishlat.
