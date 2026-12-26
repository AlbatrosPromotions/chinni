# Fikr boti

Ilovadagi "Fikr" oynasidan kelgan xabarni muallifning Telegramiga olib boradi, javobni esa odamga qaytaradi. Cloudflare Workersʼda ishlaydi, bepul tarif yetadi.

## Joylash
1. Telegramda [@BotFather](https://t.me/BotFather) ga `/newbot` yozing, nom va `bot` bilan tugaydigan username bering. U bergan kalitni hech kimga yubormang.
2. Terminalda `node bot/setup.mjs`. Kalitni soʻraydi (ekranda koʻrinmaydi), Telegramda START bosishni kutadi, Cloudflareʼga kirgizadi, hammasini joylab, sinov xabarini yuboradi.
3. Oxirida chiqqan manzilni `Resources/Info.plist` dagi `ChinniFeedback` ga yozing.

Telegramda koʻrinadigan nomi, tavsifi va rasmi: `profile.mjs` va `avatar.jpg`, ularni ham `setup.mjs` qoʻyadi.

Kalit oʻgʻirlangan boʻlsa: BotFatherʼda `/revoke`, keyin yana `node bot/setup.mjs`.

## Ishlatish
Odamning xabariga Telegramda oddiy javob yozilsa, bot uni oʻsha odamga yetkazadi. Hamma fikrlarni topish: `#chinni` deb qidirish.

Sinash: `node --test bot/*.test.mjs`. Telegramsiz: `node bot/pretend.mjs 8788`.
