import Foundation

/// Russian and English for every Uzbek text in the code. `TranslationTests` fails when one is missing.
/// Three lines each: the Uzbek exactly as in the code with `%@` for a value, then Russian, then English.
/// `%1` is the first value; `{1:файл|файла|файлов}` and `{1:file|files}` choose the form that goes with it.
///
/// Words kept the same everywhere: Savat is "Корзина" and "Trash"; bexatar is "безопасно" and "safe"; keş "кэш", "cache";
/// iş yozuvi "запись о работе", "activity record"; loyiha nusxasi "копия проекта", "project copy"; qoldiq "остатки", "leftovers"; tekşiriş "проверить", "scan"; tozalaş "очистить", "clean up".
/// Worktree, commit, branch, merge, rebase and folder names stay as they are. Russian speaks to the person as "вы".
enum Translations {
    static let table: [String: [Language: String]] = {
        var out: [String: [Language: String]] = [:]
        for block in source.components(separatedBy: "\n\n") {
            let lines = block.split(separator: "\n").map { String($0).replacingOccurrences(of: "\\n", with: "\n") }
            guard lines.count == 3 else { assertionFailure("three lines expected: \(block)"); continue }
            out[lines[0]] = [.ru: lines[1], .en: lines[2]]
        }
        return out
    }()

    private static let source = #"""
Qidiruv
Поиск
Search

Umumiy
Обзор
Overview

Loyiha nusxalari
Копии проектов
Project copies

AI agentlar
ИИ-агенты
AI agents

Dasturçi axlati
Разработка
Developer junk

Keraksiz fayllar
Лишние файлы
Junk files

Katta fayllar
Большие файлы
Large files

Bir xil fayllar
Дубликаты
Duplicates

Ilovalar
Приложения
Apps

Disk xaritasi
Карта диска
Disk map

Nimani qidiramiz?
Что ищем?
What shall we find?

Çangni artamiz,\nçinni qoladi
Пыль сметём,\nфарфор цел
The dust goes,\nthe china stays

AI agentlar\nqoldirgan izlar
Что остаётся\nот ИИ-агентов
What AI agents\nleave behind

Dasturlaşdan\nqolgan çiqindi
Что осталось\nот разработки
What coding\nleaves behind

Yiğilib qolgan\nvaqtinça fayllar
Накопившиеся\nвременные файлы
Piled-up\ntemporary files

Joyni yeb yotgan\nkatta fayllar
Большие файлы,\nсъевшие место
Large files\neating up space

Ikki marta\nsaqlangan fayllar
Одно и то же,\nно дважды
Files saved\nmore than once

Ilovani izi bilan\nöçiriş
Удаление\nбез остатков
Remove an app\nand its traces

Diskda nima\nqança joy oladi
Чем занят\nваш диск
What fills\nyour disk

Oddiy gap bilan yozing: nima, qança katta, qaçondan beri kerak emas.
Напишите обычными словами: что искать, какого размера, как давно не нужно.
Write it in plain words: what, how big, how long since you needed it.

Keraksiz va katta fayllarni, ilovalar qoldiğini bir yöla körib çiqadi. Siz tasdiqlamagunça heç narsa öçmaydi.
Разом проверит ненужные и большие файлы и остатки приложений. Без вашего согласия ничего не удалится.
Looks through junk, large files and what apps left behind in one go. Nothing is removed until you agree.

Claude Code, Cursor, Codex va boşqalardan qolgan loyiha nusxalari (worktree), keş, eski suhbat va modellar. Saqlanmagan işingiz bor-yöqligi tekşiriladi, faqat bexatarlari belgilanadi.
Копии проектов (worktree), кэш, старые чаты и модели от Claude Code, Cursor, Codex и других. Проверяем, нет ли там несохранённой работы, и отмечаем только безопасное.
Project copies (worktrees), caches, old chats and models from Claude Code, Cursor, Codex and others. Checked for unsaved work, and only what is safe gets ticked.

Xcode, simulyator, Docker va npm qoldiqlari. Faqat qayta yiğiladigan yoki yuklanadiganlari belgilanadi.
Остатки Xcode, симулятора, Docker и npm. Отмечает только то, что соберётся или скачается заново.
Leftovers from Xcode, simulators, Docker and npm. Only what can be rebuilt or downloaded again gets selected.

Ilovalar özi qayta yaratadigan fayllar. Oçiq turgan ilovalarnikiga tegilmaydi.
Файлы, которые приложения создадут заново. Файлы открытых приложений не трогает.
Files that apps create again on their own. Files of open apps are left alone.

100 MB dan katta fayllar, uzoq vaqt oçilmaganlari alohida. Qaysi biri kerakligini özingiz hal qilasiz.
Файлы больше 100 МБ, давно не открытые отдельно. Что из них нужно, решаете вы.
Files over 100 MB, with the long unopened ones apart. You decide which to keep.

Nomi har xil bölsa ham, içi aynan bir xil fayllar topiladi. Bittasi har doim joyida qoladi. Fotolar ilovasi va loyihalar içiga tegilmaydi.
Находит файлы с одинаковым содержимым, даже если имена разные. Один всегда остаётся на месте. Приложение «Фото» и папки проектов не затрагиваются.
Finds files with the same contents even under different names. One copy always stays. The Photos app and project folders are left alone.

Ilova bilan birga undan qolgan vaqtinça fayl va sozlamalarni ham topadi.
Вместе с приложением найдёт его временные файлы и настройки.
Finds an app together with the temporary files and settings it leaves behind.

Bu Macʼda git örnatilmagan, şuning uçun loyiha nusxalari (worktree) tekşirilmadi.
На этом Mac не установлен git, поэтому копии проектов (worktree) не проверялись.
Git is not installed on this Mac, so project copies (worktrees) were not checked.

%@ tasini Savatdan öçirib bölmadi. Savatni Finderʼda böşating yoki Çinniga töliq disk ruxsatini bering.
Не удалось удалить из Корзины: %1. Очистите Корзину в Finder или дайте Çinni полный доступ к диску.
Could not erase %1 {1:item|items} from the Trash. Empty the Trash in Finder or give Çinni full disk access.

%@ tasini Savatdan öçirib bölmadi. Birozdan keyin qayta urinib köring yoki Savatni Finderʼda böşating.
Не удалось удалить из Корзины: %1. Попробуйте ещё раз чуть позже или очистите Корзину в Finder.
Could not erase %1 {1:item|items} from the Trash. Try again in a moment, or empty the Trash in Finder.

Loyiha nusxalari yiğilsa, ogohlantirsin
Предупреждать, если накопятся копии проектов
Warn me when project copies pile up

Yangi versiyani tekşiriş…
Проверить обновления…
Check for Updates…

bugun
сегодня
today

keça
вчера
yesterday

%@ kun oldin
%1 {1:день|дня|дней} назад
%1 {1:day|days} ago

%@ oy oldin
%1 мес. назад
%1 {1:month|months} ago

%@ yil oldin
%1 {1:год|года|лет} назад
%1 {1:year|years} ago

Qayta tekşiriş
Проверить снова
Scan again

%@ ta topildi
Найдено: %1
%1 found

Heç narsa tanlanmagan
Ничего не выбрано
Nothing selected

%@ tanlandi
Выбрано %1
%1 selected

%@ ta, avval Savatga köçadi
%1 {1:объект|объекта|объектов}, сначала в Корзину
%1 {1:item|items}, moved to the Trash first

Tozalaş
Очистить
Clean up

%@ Savatga köçirilsinmi?
Переместить %1 в Корзину?
Move %1 to the Trash?

Hammasi qayta yaratiladi, serverda bor yoki eskirgan vaqtinça fayl.
Всё это создастся заново, есть на сервере или это старые временные файлы.
All of it gets recreated, is on the server, or is an old temporary file.

Hammasi qayta yaratiladi yoki serverda saqlangan.
Всё это создастся заново или уже есть на сервере.
All of it can be recreated or is saved on the server.

%@ tasini özingiz tanladingiz. Ularni yana bir körib çiqing.
Вы сами отметили %1 {1:объект|объекта|объектов}. Просмотрите ещё раз.
You selected %1 {1:item|items} yourself. Please take one more look.

Bekor qiliş
Отмена
Cancel

Savatga köçiriş
В Корзину
Move to Trash

Finderʼda körsatiş
Показать в Finder
Show in Finder

%@ ta
%1 шт.
%1

Belgini oliş
Снять выбор
Deselect

Bexatarlarini tanlaş
Выбрать безопасные
Select safe ones

Qoldiq topilmadi
Остатков нет
No leftovers

%@ ta qoldiq, %@
%1 {1:остаток|остатка|остатков}, %2
%1 {1:leftover|leftovers}, %2

Qoldiqlarni körsatiş
Показать остатки
Show leftovers

%@ ta topildi, jami %@
Найдено: %1, всего %2
%1 found, %2 in all

%@ ta katta fayl
%1 {1:большой файл|больших файла|больших файлов}
%1 large {1:file|files}

%@ ta ilova
%1 {1:приложение|приложения|приложений}
%1 {1:app|apps}

Disk hajmi %@
Объём диска %1
Disk size %1

Töliq disk ruxsati yöq
Нет полного доступа
No full disk access

Ruxsat hali kelmadi
Доступ не сработал
No access yet

Nima qilay?
Что делать?
What to do?

Çinnini yopib, qayta oçing
Закройте Çinni и откройте снова
Quit Çinni and open it again

Bölmasa, röyxatda − bilan olib, + bilan qayta qöşing
Не помогло? Удалите её из списка кнопкой − и добавьте снова кнопкой +
Still no? Remove it from the list with − and add it again with +

Til
Язык
Language

Tozalab qayta yoziş
Очистить и написать заново
Clear and write again

1 GB dan katta eski videolar
старые видео больше 1 ГБ
old videos over 1 GB

bir oydan beri oçilmagan loyiha nusxalari
копии проектов, не открытые месяц
project copies not opened for a month

eng katta 10 ta fayl
10 самых больших файлов
10 largest files

yarim yildan beri işlatilmagan ilovalar
приложения, не открытые полгода
apps not used for half a year

Yozganingiz va fayl nomlari şu Macʼdan taşqariga çiqmaydi.
Ваш запрос и имена файлов не покидают этот Mac.
What you write and your file names never leave this Mac.

Ilova qoldiqlari
Остатки приложений
App leftovers

Olib taşlaş
Убрать
Remove

%@ ta topildi, %@
Найдено: %1, %2
%1 found, %2

Mac tekşirilmoqda
Проверяем Mac
Scanning your Mac

Töxtatiş
Остановить
Stop

%@ hali tekşirilmagan
Ещё не проверено: %1
Not scanned yet: %1

Tekşiriş
Проверить
Scan

Qidirilmoqda
Ищем
Searching

Topilgani şu yerda körinadi.
Найденное появится здесь.
What is found will appear here.

Avval Macʼni körib çiqay
Сначала осмотрим Mac
First, a look at your Mac

Bir marta tekşirilgaç, qidiruv darrov javob beradi. Heç narsa öçmaydi.
После одной проверки поиск отвечает сразу. Ничего не удалится.
After one scan, search answers at once. Nothing gets removed.

Bunday narsa topilmadi
Ничего не нашлось
Nothing found

nimani öçirsam böladi
что можно удалить
what can I delete

Bunday nom yöq, usiz qidirildi
Такого имени нет, ищем без него
No such name, searched without it

%@ şarti bölmasa, %@ ta topiladi
Без условия «%1» найдётся %2
Without “%1”, %2 would be found

Şartni oliş
Убрать условие
Remove it

Şunga öxşaşlari bor:
Есть похожие:
Something similar:

Boşlanmoqda
Начинаем
Starting

Supurilmoqda
Подметаем
Sweeping

Fayllar Savatga köçirilmoqda
Перемещаем файлы в Корзину
Moving files to the Trash

Heç narsa köçirilmadi
Ничего не перемещено
Nothing was moved

Çinnidek toza
Чисто, как фарфор
Clean as china

%@ butunlay öçirildi.
%1 удалено навсегда.
%1 erased for good.

%@ Savatga köçirildi. Joy Savatdan öçirilgaç böşaydi.
%1 теперь в Корзине. Место освободится, когда вы удалите это из неё.
%1 moved to the Trash. The space is freed once it is erased from there.

Tayyor
Готово
Done

%@ butunlay öçirilsinmi?
Удалить %1 навсегда?
Erase %1 for good?

Butunlay öçiriş
Удалить навсегда
Erase for good

Çinni hozir Savatga köçirgan %@ ta narsa qaytarib bölmaydigan qilib öçiriladi. Savatdagi boşqa fayllaringizga tegilmaydi.
{1:Будет удалён|Будут удалены|Будут удалены} %1 {1:объект, который|объекта, которые|объектов, которые} Çinni только что переместила в Корзину. Вернуть их нельзя. Остальное в Корзине останется.
The %1 {1:item|items} Çinni just moved to the Trash will be erased and cannot be brought back. Everything else in your Trash stays.

%@ tasi joyida qoldi
Осталось на месте: %1
%1 left in place

Yangilab bölmadi. Hozirgi versiya joyida turibdi.
Обновить не удалось. Текущая версия осталась на месте.
The update did not work. Your current version is still in place.

Çinni özi turgan joyda yangilana olmaydi. Uni Applications papkasiga köçirib, qayta oçing.
Отсюда Çinni не может обновиться. Переместите её в папку Applications и откройте снова.
Çinni cannot update from where it is. Move it to the Applications folder and open it again.

Internetga ulanib bölmadi. Keyinroq yana urinib köring.
Нет связи с интернетом. Попробуйте позже.
No internet connection. Please try again later.

Yuklangan faylning imzosi tasdiqlanmadi, şuning uçun u örnatilmadi. Hozirgi versiya joyida turibdi.
Подпись загруженного файла не подтвердилась, поэтому он не установлен. Текущая версия осталась на месте.
The signature of the download could not be confirmed, so it was not installed. Your current version is still in place.

Çinni %@ çiqdi
Вышла Çinni %1
Çinni %1 is out

Nima yangiligini körib, xohlasangiz yangilang
Посмотрите, что нового, и обновите, если хотите
See what is new and update if you like

Yangi versiya qidirilmoqda
Ищем новую версию
Looking for an update

Sizda eng yangi versiya
У вас последняя версия
You are up to date

Yuklanmoqda
Загружаем
Downloading

Örnatilmoqda
Устанавливаем
Installing

Fayl tekşirilmoqda
Проверяем файл
Checking the file

Tozalaş tugaşi kutilmoqda
Ждём окончания очистки
Waiting for the clean-up

Yuklanadigan hajm: %@.
Размер загрузки: %1.
Download size: %1.

Fayl butunligi va imzosi tekşirilib, oçilmoqda.
Проверяем целостность и подпись файла и распаковываем его.
Checking the file and its signature, then unpacking it.

Tozalaş tugaşi bilan yangi versiya özi örnatiladi.
Новая версия установится сама, как только закончится очистка.
The new version installs itself as soon as the clean-up is done.

Yuklab bölindi
Загружено
Downloaded

Internetdan javob kutilmoqda
Ждём ответа из интернета
Waiting for the internet

Ulanmoqda
Подключаемся
Connecting

%@ soniya qoldi
{1:Осталась|Осталось|Осталось} %1 {1:секунда|секунды|секунд}
%1 {1:second|seconds} left

%@ daqiqa qoldi
{1:Осталась|Осталось|Осталось} %1 {1:минута|минуты|минут}
%1 {1:minute|minutes} left

Yuklaş
Загрузка
Download

Örnatiş
Установка
Install

Faylni tekşiriş
Проверка
Check

Yangilanmadi
Не обновилось
Not updated

Bir neça soniya
Пара секунд
A few seconds

Sizda %@. Yangilaş ixtiyoriy.
У вас %1. Обновлять необязательно.
You have %1. Updating is up to you.

Ilova özi yopilib, yangi versiyada qayta oçiladi.
Приложение само закроется и откроется в новой версии.
The app will close and open again in the new version.

Bu versiyani ötkazib yuboriş
Пропустить эту версию
Skip this version

Keyingisi çiqqunça taklif qilinmaydi
Не предложим, пока не выйдет следующая
Not offered again until the next one

Siz körgan papka: %@
Папка, откуда вы пришли: %1
The folder you came from: %1

“%@” içida bu yerda tozalanadigan narsa yöq
В «%1» здесь нечего очищать
Nothing to clean in “%1” here

Yakunlanmoqda
Завершаем
Finishing

Keyinroq
Позже
Later

Yangilaş
Обновить
Update

Yopiş
Закрыть
Close

%@ foiz
%1 {1:процент|процента|процентов}
%1 percent

Kuting
Подождите
Please wait

Loyiha nusxalari %@ joy egallab turibdi
Копии проектов занимают %1
Project copies take up %1

Diskda %@ böş joy qoldi.
На диске осталось %1.
%1 left on the disk.

%@ Hammasini bexatar tozalaş mumkin.
%1 Всё можно безопасно очистить.
%1 All of it is safe to clean up.

%@ %@ qismini bexatar tozalaş mumkin.
%1 Из них %2 можно безопасно очистить.
%1 Of that, %2 is safe to clean up.

%@ Keraksizlarini özingiz tanlaysiz.
%1 Ненужные выберете сами.
%1 You choose which ones to let go.

Sozlamani oçiş
Открыть настройки
Open settings

macOS sozlamalarida Çinni xabarlariga ruxsat berilmagan.
В настройках macOS уведомления от Çinni запрещены.
Notifications from Çinni are off in macOS settings.

macOS sozlamalarida Çinniga fonda işlaş taqiqlangan.
В настройках macOS для Çinni запрещена работа в фоне.
macOS settings do not allow Çinni to run in the background.

Avval Çinnini Applications papkasiga köçirib, qayta oçing.
Сначала переместите Çinni в папку Applications и откройте снова.
First move Çinni to the Applications folder and open it again.

Çinni yopiq bölsa ham kuniga bir marta qaraydi. Disk töla boşlasa, haftasiga köpi bilan bitta xabar keladi. Özi heç narsa öçirmaydi.
Смотрит раз в день, даже когда Çinni закрыта. Если диск заполняется, пришлёт не больше одного сообщения в неделю. Сама ничего не удаляет.
Looks once a day, even when Çinni is closed. If the disk is filling up, you get one message a week at most. It never removes anything itself.

Yaxşi. Yana yiğilib, disk töla boşlasa, aytaman.
Хорошо. Скажу, если снова накопятся и диск начнёт заполняться.
Good. I will tell you if they pile up and the disk fills again.

Yana yiğilib ketsa, aytib turaymi?
Сказать, если снова накопятся?
Tell you if they pile up again?

macOS ruxsat bermadi.
macOS не разрешила.
macOS did not allow it.

Ha, ogohlantir
Да, предупредить
Yes, warn me

Ogohlantiriş
Уведомления
Alerts

Hozir oçiq, avval yoping
Сейчас открыто, сначала закройте
Open now, close it first

Ilovalarning vaqtinça fayllari
Временные файлы приложений
Temporary app files

Eski iş yozuvlari
Старые записи о работе
Old activity records

Ilova uni özi qayta yaratadi
Приложение создаст это заново
The app recreates it on its own

Ilova işlaş payti yozib borgan
Приложение писало их во время работы
Written by the app while it was running

Ilova hozir oçiq, avval yoping
Приложение открыто, сначала закройте
The app is open, close it first

Yaqinda işlatilgan
Недавно использовали
Used recently

Ruxsat etilgan joydan taşqarida
Вне разрешённого места
Outside the allowed area

Himoyalangan joy
Защищённое место
A protected place

Topilmadi, allaqaçon öçirilgan
Не найдено, уже удалено
Not found, already removed

Bu loyiha nusxasi emas
Это не копия проекта
Not a project copy

Tekşiruvdan keyin özgargan: %@
Изменилось после проверки: %1
Changed since the scan: %1

Ilova oçiq. Avval uni yoping
Приложение открыто. Сначала закройте его
The app is open. Close it first

macOS ruxsat bermadi
macOS не разрешила
macOS did not allow it

%@ kundan beri tegilmagan
Не трогали %1 {1:день|дня|дней}
Untouched for %1 {1:day|days}

%@ haftadan beri tegilmagan
Не трогали %1 {1:неделю|недели|недель}
Untouched for %1 {1:week|weeks}

%@ oydan beri tegilmagan
Не трогали %1 {1:месяц|месяца|месяцев}
Untouched for %1 {1:month|months}

%@ yildan beri tegilmagan
Не трогали %1 {1:год|года|лет}
Untouched for %1 {1:year|years}

Oxirgi %@ kun
{1:Последний|Последние|Последние} %1 {1:день|дня|дней}
Last %1 {1:day|days}

Oxirgi %@ hafta
{1:Последняя|Последние|Последние} %1 {1:неделя|недели|недель}
Last %1 {1:week|weeks}

Oxirgi %@ oy
{1:Последний|Последние|Последние} %1 {1:месяц|месяца|месяцев}
Last %1 {1:month|months}

Oxirgi %@ yil
{1:Последний|Последние|Последние} %1 {1:год|года|лет}
Last %1 {1:year|years}

Loyiha nusxasi
Копия проекта
Project copy

Iş yozuvi
Запись о работе
Activity record

Ilova qoldiği
Остатки приложений
App leftovers

Ilova
Приложение
App

Video
Видео
Video

Rasm
Изображение
Image

Audio
Аудио
Audio

Arxiv
Архив
Archive

Örnatuvçi
Установщик
Installer

Hujjat
Документ
Document

AI modeli
Модель ИИ
AI model

Virtual maşina
Виртуальная машина
Virtual machine

Baza nusxasi
Копия базы
Database copy

%@ dan %@ gaça
От %1 до %2
%1 to %2

%@ dan kiçik
Меньше %1
Under %1

%@ dan katta
Больше %1
Over %1

Bugun
Сегодня
Today

Iş stolida
На рабочем столе
On the desktop

Yuklab olinganlarda
В загрузках
In Downloads

Bexatar
Безопасно
Safe

Hozir işlatilmoqda
Сейчас используется
In use now

hozir işlatilmoqda
сейчас используется
in use now

Kattasidan boşlab
Сначала большие
Largest first

Kiçigidan boşlab
Сначала маленькие
Smallest first

Eskisidan boşlab
Сначала старые
Oldest first

Yangisidan boşlab
Сначала новые
Newest first

Qayta yiğiladi, nusxa joyida qoladi
Соберётся заново, копия останется
Rebuilt when needed, the copy stays

Git uni qulflab qöygan
Git его заблокировал
Locked by git

%@ ta commit faqat şu yerda bor
%1 commit есть только здесь
%1 {1:commit exists|commits exist} only here

Saqlanmagan özgarişlar: %@ ta fayl
Несохранённые изменения: %1 {1:файл|файла|файлов}
Unsaved changes: %1 {1:file|files}

Tugallanmagan merge yoki rebase bor
Есть незавершённый merge или rebase
An unfinished merge or rebase

Içida boşqa repozitoriy bor
Внутри есть другой репозиторий
Another repository inside

Gitʼda yöq fayl bor: %@
Есть файл, которого нет в git: %1
A file git does not have: %1

%@ ta commit serverga yuborilmagan, branchʼda qoladi
Не отправлено на сервер: %1 commit, в branch останется
%1 {1:commit|commits} not pushed, kept in the branch

Hammasi serverda saqlangan
Всё сохранено на сервере
Everything is saved on the server

Git holatini öqib bölmadi
Не удалось прочитать состояние git
Could not read the git state

git endi bu papkani kuzatadi
git теперь следит за этой папкой
git now tracks this folder

Fayllar
Файлы
Files

Ekran rasmi
Снимок экрана
Screenshot

Ekran yozuvi
Запись экрана
Screen recording

Hujjatlar papkasida
В папке «Документы»
In Documents

Rasmlar papkasida
В папке «Изображения»
In Pictures

Videolar papkasida
В папке «Фильмы»
In Movies

Musiqa papkasida
В папке «Музыка»
In Music

%@ tozalansinmi?
Очистить %1?
Clean %1?

Har bir papka lagandagi bir bölak: qança katta bölsa, şunça köp joy olgan. Bosib içiga kirasiz, heç narsa öçmaydi.
Каждая папка — часть тарелки: чем она больше, тем больше места занято. Нажмите, чтобы войти внутрь. Ничего не удаляется.
Each folder is a piece of the plate: the bigger it is, the more space it takes. Click to go inside. Nothing is deleted.

%@ ta, şundan %@ tasi Savatsiz öçadi
%1 {1:объект|объекта|объектов}, минуя Корзину: %2
%1 {1:item|items}, %2 skipping the Trash

%@ tasi Savatga tuşmaydi: darhol öçadi va qaytarib bölmaydi.
Не попадут в Корзину: %1. Они удалятся сразу, вернуть их нельзя.
%1 of them {1:skips|skip} the Trash: deleted at once, with no way back.

Hammasini tanlaş
Выбрать все
Select all

%@ darhol öçdi. %@
%1 удалено сразу. %2
%1 deleted at once. %2

Disk
Диск
Disk

Uy papkasi
Домашняя папка
Home folder

macOS va boşqalar
macOS и прочее
macOS and the rest

Umumiy nusxalar
Общее для копий
Shared by copies

Böş joy
Свободно
Free space

%@ ta mayda narsa
мелочи: %1
small items: %1

Orqaga
Назад
Back

Tozalaşdan oldingi holat
Состояние до очистки
As it was before cleaning

macOS, uning vaqtinçalik fayllari va oçib bölmaydigan papkalar
macOS, её временные файлы и папки, которые нельзя открыть
macOS, its temporary files and folders that cannot be opened

Bir neça nusxa birga işlatadigan joy. Barça nusxalari öçirilsagina böşaydi
Место, общее для нескольких копий. Освободится, только если удалить их все
Space several copies share. It is freed only when all of them are gone

Töliq disk ruxsati berilsa, yana köproq papka körinadi.
С полным доступом к диску будет видно больше папок.
With full disk access more folders will show.

Bu yerni “%@” bölimida bexatar tozalaş mumkin
Это место можно безопасно очистить в разделе «%1»
This can be cleaned safely in “%1”

Hozir işlatilmoqda, işi tugagaç urinib köring
Сейчас используется, попробуйте позже
In use right now, try again when it finishes

Uning öz dasturi öçira olmadi
Его собственная программа не смогла это удалить
Its own program could not delete it

Paketlar keşi
Кэш пакетов
Package caches

Oçilmaydigan simulyatorlar
Нерабочие симуляторы
Simulators that cannot open

Boşqa keş
Другой кэш
Other caches

Kerak bölsa, özi qayta yuklaydi
При необходимости скачается заново
Downloaded again when needed

Yuklab olingan model, qayta yuklaş uzoq çöziladi
Скачанная модель, качать заново долго
Downloaded model, slow to get again

Sinov brauzerlari, keyin qölda qayta yuklanadi
Браузеры для тестов, скачать заново придётся вручную
Test browsers, you would have to download them again yourself

yiğilgan kod
собранный код
compiled code

keş
кэш
cache

kengaytma fayllari
файлы расширений
extension files

%@ özi qayta yaratadi
%1 создаст заново
%1 recreates it

Yiğiş natijasi, Xcode qayta yiğadi
Результат сборки, Xcode соберёт заново
Build output, Xcode builds it again

Xcode qayta yaratadi
Xcode создаст заново
Xcode recreates it

Xcode qayta yuklaydi
Xcode скачает заново
Xcode downloads it again

Hujjatlar keşi
Кэш документации
Documentation cache

Çiqarilgan ilova nusxalari, qayta tiklanmaydi
Выпущенные сборки приложений, не восстановятся
Released app builds, cannot be made again

Şu versiyali iPhone ulansa, qayta köçiriladi
Скопируется снова, если подключить iPhone с этой версией
Copied again when an iPhone with this version is connected

iPhone fayllari
Файлы iPhone
iPhone files

Şu versiyali soat ulansa, qayta köçiriladi
Скопируется снова, если подключить часы с этой версией
Copied again when a watch with this version is connected

Apple Watch fayllari
Файлы Apple Watch
Apple Watch files

Simulyator oçilganda qayta yaratiladi
Создастся заново при запуске симулятора
Recreated when a simulator opens

Simulyator keşi
Кэш симулятора
Simulator cache

Avtomatik sinovdan qolgan simulyator nusxasi
Копия симулятора от автотестов
Simulator copy left by automated tests

Sinov nusxasi
Тестовая копия
Test copy

npx vositalari
Инструменты npx
npx tools

Hozir işlayotgan vosita şu yerdan oçilgan bölişi mumkin
Отсюда может работать открытый сейчас инструмент
A tool you are using may be running from here

Yarn (yangi)
Yarn (новый)
Yarn (new)

Loyihalar kutubxonani şu yerdan oçadi
Проекты берут библиотеки отсюда
Projects load their libraries from here

pnpm ombori
Хранилище pnpm
pnpm store

Loyihalar bilan umumiy, kamroq joy böşaşi mumkin
Общее с проектами, может освободиться меньше
Shared with projects, may free less

Composer (eski joyi)
Composer (старое место)
Composer (old location)

Swift paketlari
Пакеты Swift
Swift packages

Go yiğiş keşi
Кэш сборки Go
Go build cache

Go qayta yiğadi
Go соберёт заново
Go builds it again

Gradle versiyalari
Версии Gradle
Gradle versions

Özingiz örnatgan kutubxonalar ham bölişi mumkin
Здесь могут быть и ваши собственные библиотеки
May hold libraries you installed yourself

Dart va Flutter
Dart и Flutter
Dart and Flutter

Loyihalarda qaytadan pub get kerak böladi
В проектах придётся снова выполнить pub get
Projects will need pub get again

Android SDK keşi
Кэш Android SDK
Android SDK cache

Emulyator, içida ilovalari va maʼlumotlari bor
Эмулятор со своими приложениями и данными
Emulator with its apps and data

Emulyator
Эмулятор
Emulator

Emulyatorlar şu tizim bilan işlaydi, qayta yuklanadi
Нужен эмуляторам, можно скачать заново
Emulators need it, can be downloaded again

Tizim fayli
Образ системы
System image

PyTorch modellari
Модели PyTorch
PyTorch models

Nima ekanini bilsangiz, tanlang
Выбирайте, если знаете, что это
Select it if you know what it is

uvx vositalari şu yerdan oçilgan bölişi mumkin
Отсюда могут работать инструменты uvx
uvx tools may be running from here

Hozir işlatilmoqda, işi tugagaç tozalang
Сейчас используется, очистите позже
In use right now, clean it when it finishes

Hozir oçiq, avval öçiring
Сейчас запущен, сначала выключите
Running right now, shut it down first

Içida sinov ilovalari va maʼlumotlari bor
Внутри тестовые приложения и данные
Holds test apps and their data

%@ örnatilmagan, bu simulyator oçilmaydi
%1 не установлена, этот симулятор не откроется
%1 is not installed, this simulator cannot open

Savatsiz öçadi. %@
Удаляется, минуя Корзину. %1
Skips the Trash. %1

%@ tizimi
Система %1
%1 system

Kerak bölsa, Xcodeʼdan qayta yuklanadi
Можно снова скачать из Xcode
Can be downloaded again from Xcode

Yiğiş keşi
Кэш сборки
Build cache

Keyingi yiğişda qayta yaratiladi
Создастся заново при следующей сборке
Recreated on the next build

Nomsiz qolgan obrazlar
Образы без имени
Images without a name

Ularni heç bir konteyner işlatmaydi
Их не использует ни один контейнер
No container uses them

Simulyatorlar
Симуляторы
Simulators

Kod muharrirlari
Редакторы кода
Code editors

Menyu qatorida tursin
Показывать в строке меню
Show in the menu bar

%@ joy böşadi
Освободилось %1
%1 freed

Ha, yopilsin
Да, закрыть
Yes, close it

Ha, töxtatilsin
Да, остановить
Yes, stop it

Ha, uxlasin
Да, усыпить
Yes, sleep

Lagan yaltiradi. Endi diskni ham tozalaymizmi?
Тарелка сияет. Почистим и диск?
The plate shines. Shall we clean the disk too?

%@ yopilyapti
%1 закрывается
%1 is closing

%@ hali oçiq. Balki saqlaş haqida sörayotgandir.
%1 ещё открыто. Возможно, спрашивает о сохранении.
%1 is still open. It may be asking about saving.

Allaqaçon yopilgan ekan
Уже закрыто
It has already closed

macOS buni töxtatişga ruxsat bermadi
macOS не разрешила это остановить
macOS did not allow stopping this

%@. Mac qayta yonganda özi yana yonadi.
%1. После перезагрузки запустится снова.
%1. It starts again after a restart.

Töxtaşi söraldi, hali tugamadi
Попросили остановиться, но ещё работает
Asked to stop, still running

%@ uzildi, endi sugursangiz böladi
%1 отключён, можно вынимать
%1 is ejected, you can unplug it

%@ band. Undagi oçiq fayllarni yoping.
%1 занят. Закройте файлы на нём.
%1 is busy. Close the files open on it.

Nusxa olindi: %@
Скопировано: %1
Copied: %1

macOS ruxsat bermadi. Tizim sozlamalarida Kiriş obyektlariga qarang.
macOS не разрешила. Проверьте «Объекты входа» в Системных настройках.
macOS did not allow it. Check Login Items in System Settings.

Yöq
Нет
No

W
Вт
W

%@/s
%1/с
%1/s

Mbit/s
Мбит/с
Mbit/s

1 daqiqadan kam
меньше минуты
under a minute

%@ daqiqa
%1 мин
%1 min

%@ soat
%1 ч
%1 h

%@ kun
%1 {1:день|дня|дней}
%1 {1:day|days}

%@ soat %@ daqiqa
%1 ч %2 мин
%1 h %2 min

bugun töladi
хватит лишь на сегодня
fills up today

%@ kunda töladi
хватит на %1 {1:день|дня|дней}
fills up in %1 {1:day|days}

%@ haftada töladi
хватит на %1 {1:неделю|недели|недель}
fills up in %1 {1:week|weeks}

%@ oyda töladi
хватит на %1 {1:месяц|месяца|месяцев}
fills up in %1 {1:month|months}

Ekran xizmati
Служба экрана
Screen service

macOS xizmatlari
Службы macOS
macOS services

Suratlar tahlili
Анализ фото
Photo analysis

macOS yangilanişi
Обновление macOS
macOS update

Baza
База данных
Database

Boşqalar
Остальное
Other

Xotira
Память
Memory

Protsessor
Процессор
Processor

Batareya
Батарея
Battery

Tarmoq
Сеть
Network

Loyihalar
Проекты
Projects

Mac uxlaşiga xalaqit
Не дают Mac уснуть
Keeping the Mac awake

Ulangan qurilmalar
Устройства
Devices

Sozlamalar
Настройки
Settings

Oçiq portlar
Открытые порты
Open ports

Savat
Корзина
Trash

Diskdagi böş joy
Свободное место
Free space

Protsessor yuklamasi
Загрузка процессора
Processor load

Çip harorati
Температура чипа
Chip temperature

Heç narsa, faqat lagan
Ничего, только тарелка
Nothing, only the plate

Qarayapman
Проверяю
Checking

Hammasi joyida
Всё в порядке
All is well

Xotira yetişmayapti
Не хватает памяти
Not enough memory

Xotira kam qoldi
Памяти мало
Running low on memory

Mac qizib ketgan
Mac перегрелся
Your Mac is hot

Diskda joy qolmadi
На диске нет места
The disk is full

Protsessor töla band
Процессор загружен
Processor is maxed out

macOS özi işlayapti
Работает сама macOS
macOS is busy

Quvvat tejalyapti
Экономия энергии
Saving power

Bir soniya.
Секунду.
One moment.

%@ ta unutilgan server
%1 {1:забытый сервер|забытых сервера|забытых серверов}
%1 forgotten {1:server|servers}

%@ loyihasi
проект %1
project %1

Mac yengil işlayapti, heç narsa qiliş şart emas.
Mac работает легко, делать ничего не нужно.
Your Mac is running smoothly. Nothing to do.

%@ sekin diskka köçirilgan.
%1 вынесено на медленный диск.
%1 has moved to the slower disk.

Ilovalar joy talaşyapti.
Приложениям тесно в памяти.
Apps are competing for memory.

%@ %@ joyni bekorga band qilib turibdi.
%1 Зря занимают память: %2.
%1 Wasting memory: %2.

%@ Eng köp olgani: %@.
%1 Больше всех занимает %2.
%1 Using the most: %2.

Sovuş uçun sekinlaşdi. Eng band qilgani: %@.
Замедлился, чтобы остыть. Больше всех грузит: %1.
It slowed down to cool off. The heaviest load is %1.

Sovuş uçun sekinlaşdi.
Замедлился, чтобы остыть.
It slowed down to cool off.

Atigi %@ böş. macOSʼning öziga ham joy yetmayapti.
Свободно всего %1. Места не хватает даже самой macOS.
Only %1 left. Even macOS is short of space.

Boşqa işlar navbat kutib turibdi.
Остальное ждёт очереди.
Other work has to wait its turn.

Eng köp olgani: %@, %@.
Больше всех берёт %1, %2.
Used most by %1, %2.

Spotlight fayllarni qidiruvga tayyorlayapti. Özi tugaydi, kutiş kifoya.
Spotlight готовит файлы к поиску. Закончит сам, просто подождите.
Spotlight is preparing files for search. It will finish on its own.

Time Machine zaxira nusxa olyapti. Özi tugaydi, kutiş kifoya.
Time Machine делает резервную копию. Закончит сам, просто подождите.
Time Machine is backing up. It will finish on its own.

Suratlar tahlil qilinyapti. Özi tugaydi, kutiş kifoya.
Идёт анализ фотографий. Закончится сам, просто подождите.
Photos are being analyzed. It will finish on its own.

macOS yangilaniş ustida işlayapti. Özi tugaydi, kutiş kifoya.
macOS готовит обновление. Закончит сама, просто подождите.
macOS is working on an update. It will finish on its own.

iCloud fayllarni moslayapti. Özi tugaydi, kutiş kifoya.
iCloud синхронизирует файлы. Закончит сам, просто подождите.
iCloud is syncing files. It will finish on its own.

Batareya uzoqroq yetsin deb Mac sekinroq işlayapti.
Mac работает медленнее, чтобы батареи хватило дольше.
Your Mac runs slower to make the battery last longer.

Joy böşatiş
Освободить место
Free up space

%@ni yopiş
Закрыть %1
Close %1

Unutilgan dasturni töxtatiş
Остановить забытый сервер
Stop the forgotten server

%@ ta unutilgan dasturni töxtatiş
Остановить %1 {1:забытый сервер|забытых сервера|забытых серверов}
Stop %1 forgotten {1:server|servers}

Loyihani köriş
Посмотреть проект
See project

%@ni köriş
Посмотреть %1
See %1

Böşatiş…
Освободить…
Free up…

Yopiş…
Закрыть…
Close…

Töxtatiş…
Стоп…
Stop…

Böşatiş
Освободить
Free up

Körsatiş
Показать
Show

Ölçaş
Измерить
Speed test

Tejaş
Экономить
Save

eng köpi %@
в основном %1
mostly %1

köpi %@
больше у %1
mostly %1

öqiş va yoziş %@
обмен %1
read and write %1

sarfi %@
расход %1
using %1

%@ yetadi
ещё %1
%1 left

quvvat olyapti
заряжается
charging

tokda
от сети
plugged in

joy kam
мало места
low on space

%@ böş
%1 свободно
%1 free

Disk qaçon tölişini aytiş uçun yana %@ kun kuzatişim kerak.
Понаблюдаю ещё %1 {1:день|дня|дней} и скажу, когда диск заполнится.
Give me %1 more {1:day|days} and I can tell when the disk will fill up.

Oxirgi kunlarda disk sezilarli tölmadi.
В последние дни диск почти не заполнялся.
The disk has barely filled up lately.

Kuniga örtaça %@ qöşilyapti. Şunday ketsa, disk %@.
В среднем прибавляется %1 в день. При таком темпе места %2.
About %1 is added a day. At this rate the disk %2.

Yetarli
Хватает
Enough left

Kam qoldi
Остаётся мало
Running low

Yetişmayapti
Не хватает
Not enough

%@ band
%1 занято
%1 used

kam qoldi
мало
running low

yetişmayapti
не хватает
not enough

%@da töladi
зарядится через %1
full in %1

Quvvat olyapti
Заряжается
Charging

Töla, tokda
Заряжена, от сети
Full, plugged in

Tokka ulangan
От сети
Plugged in

Yana %@
Ещё %1
%1 left

Batareyada
От батареи
On battery

Ulanmagan
Не подключено
Not connected

himoyasiz
без защиты
not protected

Kabel
Кабель
Cable

Ulangan
Подключено
Connected

Bu Wi‑Fi himoyalangan (%@). Parolini bilmagan odam yuborgan narsangizni öqiy olmaydi.
Этот Wi‑Fi защищён (%1). Кто не знает пароля, не прочтёт то, что вы отправляете.
This Wi‑Fi is protected (%1). Nobody without the password can read what you send.

Bu Wi‑Fi himoyasi eskirgan (%@). Router sozlamasidan WPA2 yoki WPA3 ni tanlang.
Защита этого Wi‑Fi устарела (%1). Выберите WPA2 или WPA3 в настройках роутера.
This Wi‑Fi uses outdated protection (%1). Choose WPA2 or WPA3 in the router settings.

Bu Wi‑Fi himoyasiz. Parol va töloqlarni VPN orqali yoki telefon internetida qiling.
Этот Wi‑Fi без защиты. Пароли и платежи лучше через VPN или мобильный интернет.
This Wi‑Fi is not protected. Use a VPN or your phone’s internet for passwords and payments.

macOS bu Wi‑Fi himoyasi haqida maʼlumot bermadi.
macOS не сообщила о защите этого Wi‑Fi.
macOS did not say how this Wi‑Fi is protected.

%@ ta Claude işlayapti
Claude за работой: %1
%1 Claude {1:session|sessions} at work

Claude işlamayapti
Claude не работает
Claude is not running

%@ ta Claude
Claude: %1
%1 Claude {1:session|sessions}

%@ ta nusxa
%1 {1:копия|копии|копий}
%1 {1:copy|copies}

%@ şu orqali işlaydi
Через него работает %1
%1 depends on it

%@dan beri oçiq, Mac bilan yonadi
Работает %1, запускается вместе с Mac
Running for %1, starts with the Mac

%@dan beri oçiq
Работает %1
Running for %1

%@dan beri oçiq, ulangan heç kim yöq
Работает %1, подключений нет
Running for %1, no connections

Çinni, siz aytgunça
Çinni, пока не скажете
Çinni, until you say so

Çinni, %@ gaça
Çinni, до %1
Çinni, until %1

Mac siz aytgunça uxlamaydi.
Mac не уснёт, пока вы не скажете.
The Mac stays awake until you say so.

Mac %@ gaça uxlamaydi.
Mac не уснёт до %1.
The Mac stays awake until %1.

%@ ta, %@ tasi bekor
%1, без дела: %2
%1, %2 idle

%@ majburan yopilsinmi? Saqlanmagan iş yöqoladi.
Закрыть %1 принудительно? Несохранённая работа пропадёт.
Force %1 to quit? Unsaved work will be lost.

Majburan töxtatiş…
Остановить принудительно…
Force stop…

Majburan yopiş…
Закрыть принудительно…
Force quit…

Ha, majburan yopilsin
Да, закрыть
Yes, force quit

%@ majburan ham yopilmadi. Macʼni qayta yoqiş yordam beradi.
%1 не закрылось даже принудительно. Поможет перезагрузка.
Even forced, %1 did not quit. Restarting the Mac will help.

Majburan töxtatilsinmi? Tugamagan işi yöqoladi.
Остановить принудительно? Незаконченная работа пропадёт.
Force it to stop? Unfinished work will be lost.

Ha, majburan töxtatilsin
Да, остановить
Yes, force it

Töxtatilyapti
Останавливаю
Stopping

%@ böşatiş…
Освободить %1…
Free up %1…

Uzilmoqda
Отключается
Ejecting

%@ band. Undagi faylni %@ oçib turibdi.
%1 занят. Файл на нём открыт в %2.
%1 is in use. %2 has a file open on it.

%@ yopilsinmi? Saqlanmagan iş bölsa, ilova özi söraydi.
Закрыть %1? Если что‑то не сохранено, приложение спросит само.
Close %1? The app will ask about any unsaved work.

%@ ta unutilgan server töxtatilsinmi? %@ böşaydi, kodga tegilmaydi.
Остановить %1 {1:забытый сервер|забытых сервера|забытых серверов}? Освободится %2, код не пострадает.
Stop %1 forgotten {1:server|servers}? This frees %2 and leaves the code alone.

Baza töxtatilsinmi? Unga ulangan saytlar işlamay qoladi.
Остановить базу данных? Сайты, которые её используют, перестанут работать.
Stop the database? Sites that use it will stop working.

%@ töxtatilsinmi? %@ oçilmay qoladi, kodga tegilmaydi.
Остановить %1? %2 перестанет открываться, код не пострадает.
Stop %1? %2 will no longer open; the code is left alone.

%@ töxtatilsinmi? Sayti oçilmay turadi, kodga tegilmaydi.
Остановить %1? Сайт не будет открываться, код не пострадает.
Stop %1? Its site will not open; the code is left alone.

%@ Mac qayta yonganda özi yana yonadi.
%1 После перезагрузки Mac запустится снова.
%1 It starts again when the Mac restarts.

%@ Uni boşqa dastur yoqqan, özi yana yonişi mumkin.
%1 Его запустила другая программа, он может включиться снова.
%1 Another program started it, so it may come back.

%@ loyihasida Claude töxtatilsinmi? Bajarayotgan işi yarmida qoladi, suhbat özi saqlanadi.
Остановить Claude в проекте %1? Работа прервётся на середине, но разговор сохранится.
Stop Claude in %1? Its work will be cut off, but the conversation is kept.

%@ loyihasida %@ töxtatilsinmi? Bajarayotgan işi yarmida qoladi.
Остановить %2 в проекте %1? Работа прервётся на середине.
Stop %2 in %1? Its work will be cut off.

Mac hozir uxlasinmi? %@ ta Claude işlayapti, uyğonguniça töxtab turadi.
Усыпить Mac сейчас? Claude за работой: %1. До пробуждения всё встанет на паузу.
Put the Mac to sleep now? %1 Claude {1:session is|sessions are} at work and will pause until it wakes.

Mac hozir uxlasinmi?
Усыпить Mac сейчас?
Put the Mac to sleep now?

Tayyor, %@ xotira böşadi
Готово, освободилось %1 памяти
Done, %1 of memory freed

Hozir
Сейчас
Now

%@ oldin
%1 назад
%1 ago

%@ grafigi
График за %1
Chart of the last %1

Grafikni bosing: oşa paytda kim işlagani çiqadi.
Нажмите на график, и станет видно, что работало в тот момент.
Click the chart to see what was running at that moment.

Hozirga qaytiş
К текущему моменту
Back to now

Oşa paytni köriş
Показать этот момент
Show that moment

Protsessorni band qilganlar:
Процессор занимали:
Using the processor:

Xotirani band qilganlar:
Память занимали:
Using the memory:

Diskni band qilganlar:
Диск нагружали:
Using the disk:

Internetni işlatganlar:
Интернетом пользовались:
Using the internet:

Loyihalarda işlaganlar:
Работали в проектах:
Working in projects:

Mac %@ soniya qotgan edi:
Mac зависал на %1 {1:секунду|секунды|секунд}:
Your Mac was frozen for %1 {1:second|seconds}:

Mac %@ soniya qotdi
Mac завис на %1 {1:секунду|секунды|секунд}
Your Mac froze for %1 {1:second|seconds}

Protsessorni %@ band qilgan edi: %@.
Больше всего процессор занимало %1: %2.
%1 was using most of the processor: %2.

Xotira yetmay qoldi. %@ bir daqiqada yana %@ olib qöydi.
Не хватило памяти. За минуту %1 заняло ещё %2.
Memory ran out. %1 took another %2 within a minute.

Xotira yetmay qoldi. Eng köpi %@ da edi: %@.
Не хватило памяти. Больше всего занимало %1: %2.
Memory ran out. %1 was holding the most: %2.

Diskni eng köp %@ işlatgan edi: %@.
Больше всего диск нагружало %1: %2.
%1 was using the disk the most: %2.

Sababi bu raqamlarda körinmaydi: protsessor ham, xotira ham yetarli edi.
По этим цифрам причина не видна: процессора и памяти хватало.
These figures do not show why: there was enough processor and memory.

Oşa paytda hamma dastur tinç edi.
В тот момент все программы были спокойны.
Every app was quiet at that moment.

Oşa paytda eng köp olganlar
Кто занимал больше всего в тот момент
Who held the most at that moment

Oşa paytda eng köp işlatganlar
Кто нагружал больше всего в тот момент
Who used the most at that moment

Oşa paytda protsessorni band qilganlar
Кто занимал процессор в тот момент
Who used the processor at that moment

bir daqiqada +%@
+%1 за минуту
+%1 within a minute

hozir yopiq
сейчас закрыто
not open now

Disk qançalik işlayapti
Как работает диск
How busy the disk is

heç kim band qilmagan
никто не грузит
nobody in particular

Keça
Вчера
Yesterday

%@: %@ böş
%1: свободно %2
%1: %2 free

%@ soniya oldin
%1 с назад
%1 s ago

böş, jami %@
свободно, всего %1
free of %1

Qaçon töladi
Когда заполнится
When it fills up

Nima joy olyapti
Что занимает место
What takes up space

Keraksiz loyiha nusxalari
Ненужные копии проектов
Unneeded project copies

Körişga ruxsat yöq
Нет доступа
No access

SSD holati
Состояние SSD
SSD health

Umridan işlatilgani
Израсходовано ресурса
Lifespan used

Şu paytgaça yozilgan
Записано за всё время
Total written

Harorati
Температура
Temperature

Dasturçilar uçun
Для разработчиков
For developers

Dasturçilar uçun bölimlar
Разделы для разработчиков
Sections for developers

Vaqtinça fayl
Временный файл
Temporary file

%@ kun yetadi
на %1 {1:день|дня|дней}
%1 {1:day|days} left

%@ hafta yetadi
на %1 {1:неделю|недели|недель}
%1 {1:week|weeks} left

qizigan
перегрелся
too hot

töla band
занят
maxed out

tugayapti
садится
running out

himoyalangan
защищён
protected

himoyasi eski
защита устарела
old protection

%@ tasi bekor
без дела: %1
%1 idle

Umumiy holati
Общее состояние
Overall state

Muammo bor, nusxa oling
Есть проблема, сделайте копию
There is a problem, back up now

Soğlom
Исправен
Healthy

band, jami %@. %@.
занято из %1. %2.
used of %1. %2.

macOS özi
Сама macOS
macOS itself

Siqib saqlangani
Хранится сжато
Kept compressed

Kerak bölsa böşaydigani
Освободится при необходимости
Freed when needed

Siğmay, diskka ötgani
Не поместилось и ушло на диск
Didn’t fit, moved to the disk

Eng köp olganlar
Больше всех занимают
Using the most

hozir
сейчас
now

Ventilyator
Вентилятор
Fan

Mac yeyayotgan quvvat
Потребление Mac
Mac power use

Öçmay işlagani
Без перезагрузки
Up for

Eng köp işlatayotganlar
Больше всех грузят
Working the hardest

band. Mac biroz iliq.
занято. Mac немного тёплый.
busy. The Mac is a little warm.

band. Mac qizigan, özini sekinlaştirdi.
занято. Mac горячий и замедлился.
busy. The Mac is hot and slowed itself down.

band
занято
busy

Jim turibdi
Не крутится
Not spinning

%@ ayl/daq
%1 об/мин
%1 rpm

Yadrolar
Ядра
Cores

Quvvatni tejaş sozlamasi
Настройки энергосбережения
Power saving settings

Siğimi, yangisiga nisbatan
Ёмкость от исходной
Capacity, compared with new

macOS maslahati
Совет macOS
macOS advises

Almaştiriş kerak
Нужна замена
Needs replacing

Zaryad sikllari
Циклы зарядки
Charge cycles

Kirayotgan quvvat
Поступает
Power coming in

Sarflanayotgan quvvat
Расходуется
Power going out

Zaryadlagiç
Адаптер питания
Charger

Quvvatni köp yeyayotganlar
Больше всех тратят заряд
Using the most power

yuklab olinyapti, %@ yuborilyapti
загружается, %1 отправляется
coming in, %1 going out

Ulaniş
Подключение
Connection

Signal
Сигнал
Signal

Kuçli
Сильный
Strong

Örtaça
Средний
Fair

Kuçsiz
Слабый
Weak

Router bilan tezlik
Скорость до роутера
Speed to the router

%@ Mbit/s
%1 Мбит/с
%1 Mbit/s

Ulaniş manzili
IP‑адрес
IP address

Yoqilgan
Включён
On

macOS himoya devori
Брандмауэр macOS
macOS firewall

Öçiq
Выключен
Off

Himoya devori begona kompyuterlardan keladigan ulanişlarni tösadi. Kafe yoki aeroport Wi‑Fi tarmoğida foydali.
Брандмауэр не пускает подключения с чужих компьютеров. Полезен в Wi‑Fi кафе и аэропортов.
The firewall blocks connections from other computers. Useful on café and airport Wi‑Fi.

Internet tezligini ölçaş
Измерить скорость интернета
Measure internet speed

20 soniyaça oladi va bir neça yuz MB yuklaydi.
Займёт около 20 секунд и несколько сотен МБ трафика.
Takes about 20 seconds and a few hundred MB of data.

Tezlik ölçanmoqda, yana %@ soniya
Измеряю скорость, ещё %1 сек.
Measuring speed, %1 seconds left

Tezlik ölçanmoqda, natija hisoblanyapti
Измеряю скорость, считаю результат
Measuring speed, almost done

Bir neça yuz MB yuklaydi
Тратит несколько сотен МБ
Uses a few hundred MB

tezlik ölçanmoqda
измеряю скорость
measuring speed

yuklab oliş
загрузка
download

yuboriş
отправка
upload

ms
мс
ms

keçikiş
задержка
delay

Qayta ölçaş
Измерить снова
Measure again

Ölçab bölmadi. Internet ulanganini tekşiring.
Измерить не удалось. Проверьте подключение к интернету.
Could not measure. Check the internet connection.

Hozir heç bir loyihada iş ketmayapti.
Сейчас ни в одном проекте ничего не запущено.
Nothing is running in any project right now.

xotira %@ ta loyihada. %@.
памяти в %1 {1:проекте|проектах|проектах}. %2.
of memory in %1 {1:project|projects}. %2.

%@ yadro
ядра: %1
%1 cores

Oçiş
Открыть
Open

Endi uxlasin
Пусть засыпает
Let it sleep

Mac uxlamay turişi kerakmi?
Не давать Mac уснуть?
Keep your Mac awake?

1 soat
1 час
1 hour

4 soat
4 часа
4 hours

Özim aytgunimça
Пока не скажу
Until I say so

Dasturlardan heç biri uxlatmay turgani yöq.
Ни одна программа не мешает Mac уснуть.
No program is keeping the Mac awake.

Bu dasturlar oçiq ekan, Mac özi uxlamaydi. Batareyada bölsa, u tezroq tugaydi.
Пока они открыты, Mac сам не уснёт, а батарея сядет быстрее.
While these are open the Mac will not sleep, and the battery drains faster.

Ekranni ham öçirmayapti
Не гасит и экран
Keeps the screen on too

Ekran öçadi, Mac uxlamaydi
Экран гаснет, Mac не спит
Screen turns off, Mac stays awake

Macʼni hozir uxlatiş
Усыпить Mac сейчас
Put the Mac to sleep now

Qarayapman.
Проверяю.
Checking.

Hozir heç narsa ulanmagan.
Сейчас ничего не подключено.
Nothing is connected right now.

Uziş
Извлечь
Eject

%@ böş, jami %@
свободно %1 из %2
%1 free of %2

Ğilofida %@%
В футляре %1%
Case at %1%

Quvvati oz qoldi, zaryadlab qöying
Заряд на исходе, пора зарядить
Running low, time to charge it

Kataklar
Плитки
Tiles

Qatorlar
Строки
Rows

Joyini almaştiriş uçun çap çetidan uşlab torting.
Чтобы поменять местами, потяните за левый край.
To reorder, drag by the left edge.

Lagan yonida turadigan son
Число рядом с тарелкой
Number next to the plate

Mac yonganda özi çiqsin
Открывать при входе
Open at login

Menyu qatoridan olib taşlaş
Убрать из строки меню
Remove from the menu bar

Yuqoriga
Выше
Move up

Pastga
Ниже
Move down

Nusxa oliş
Скопировать
Copy

1 soat uxlatma
Не спать 1 час
Awake for 1 hour

Diskni uziş
Извлечь диск
Eject disk

Böş
Пусто
Empty

Mac yonganda ham çiqib tursinmi?
Показывать и после входа в систему?
Show it at login too?

Ha
Да
Yes

Çinnini oçiş
Открыть Çinni
Open Çinni

Uxlatiş
Усыпить
Sleep

Tezlikni ölçaş
Измерить скорость
Measure speed

Yaşiriş
Скрыть
Hide

Rasmlar
Фото и картинки
Pictures

Videolar
Видео
Videos

Ovoz va musiqa
Звук и музыка
Audio and music

Hujjatlar
Документы
Documents

Arxiv va örnatuvçilar
Архивы и установщики
Archives and installers

Boşqa fayllar
Другие файлы
Other files

fayl özgargan
файл изменился
the file has changed

boşqa nusxasi qolmagan
другой копии не осталось
no other copy is left

Kattaroq köriş
Посмотреть крупнее
View larger

%@ ta bir xil fayl, har biri %@
%1 {1:одинаковый файл|одинаковых файла|одинаковых файлов}, каждый %2
%1 identical {1:file|files}, %2 each

Yana %@ tasini körsatiş
Показать ещё %1
Show %1 more

Yana %@ tasi diskda alohida joy olmaydi, şuning uçun körsatilmadi.
Ещё %1 не {1:занимает|занимают|занимают} отдельного места на диске, поэтому не {1:показан|показаны|показаны}.
%1 more {1:takes|take} no space of {1:its|their} own on the disk, so {1:it is|they are} not listed.

Şunisi qolsin
Оставить этот
Keep this one

joyida qoladi
остаётся
stays

Ortiqçasini tanlaş
Выбрать лишние
Select extras

Har bir fayldan kamida bitta nusxa joyida qoladi.
Хотя бы одна копия каждого файла останется на месте.
At least one copy of every file stays where it is.

Yordamçi
Помощник
Assistant

Nima qilamiz?
Что сделаем?
What shall we do?

Muammoni öz sözingiz bilan ayting. Yordamçi Çinni bilganlariga qarab reja tuzadi, tanlaş va tasdiqlaş sizda qoladi.
Расскажите о проблеме своими словами. Помощник составит план по данным Çinni, а выбирать и подтверждать будете вы.
Describe the problem in your own words. The assistant makes a plan from what Çinni knows; choosing and confirming stay with you.

Videoga 50 GB joy kerak
Нужно 50 ГБ для видео
I need 50 GB for a video

Mac nega sekin?
Почему Mac тормозит?
Why is my Mac slow?

Qaysi ilovalar menga kerak emas?
Какие приложения мне не нужны?
Which apps don’t I need?

Tugagan loyihalardan nima qoldi?
Что осталось от старых проектов?
What is left of finished projects?

Yordamçingizni\nulang
Подключите\nпомощника
Connect your\nassistant

API kalit
API-ключ
API key

Tekşirilmoqda
Проверяю
Checking

Ulaş
Подключить
Connect

Kalit faqat şu Macʼning Keychainʼida turadi va faqat egasiga yuboriladi.
Ключ хранится только в Связке ключей этого Mac и отправляется только тому, кто его выдал.
The key stays in this Mac’s Keychain and goes only to the company that issued it.

Bu %@ kaliti.
Это ключ %1.
This is a %1 key.

Bu kimning kaliti?
Чей это ключ?
Whose key is this?

Bu %@ hisobini boşqaradigan admin kaliti, u savolga javob bermaydi. Oddiy API kalit yarating.
Это админ-ключ для управления аккаунтом %1, на вопросы он не отвечает. Создайте обычный API-ключ.
This is an admin key for managing a %1 account and cannot answer questions. Create a regular API key.

Bu obunaga kiriş belgisi, API kalit emas. Anthropic uni boşqa ilovalarda işlatişga ruxsat bermaydi.
Это токен входа в подписку, а не API-ключ. Anthropic не разрешает использовать его в других приложениях.
This signs in to a subscription and is not an API key. Anthropic does not allow it in other apps.

Bu kalitga öxşamaydi. Uni böş joysiz, töliq nusxalang.
Не похоже на ключ. Скопируйте его целиком, без пробелов.
This does not look like a key. Copy all of it, without spaces.

Kalit oliş
Взять ключ
Get a key

Max, Ultra va Team obunasiga oylik API puli kiradi, uni claude.ai sozlamalarida yoqiş kerak.
В подписки Max, Ultra и Team входит ежемесячная сумма на API, её нужно включить в настройках claude.ai.
Max, Ultra and Team plans include monthly API credit; claim it in the claude.ai settings.

ChatGPT obunasi bunga kirmaydi, API hisobi alohida töldiriladi.
Подписка ChatGPT сюда не входит, счёт API пополняется отдельно.
A ChatGPT subscription does not cover this; API credit is bought separately.

Tekin darajasi bor. Unda Google yuborilgan narsadan öz modellarini yaxşilaşda foydalanadi, pullikda yöq.
Есть бесплатный уровень. На нём Google использует отправленное для улучшения своих моделей, на платном — нет.
Has a free tier. There Google uses what is sent to improve its models; on the paid tier it does not.

Savol
Вопрос
Question

Boşqa kalit qöyiş
Вставить другой ключ
Use another key

Reja tuziş
Составить план
Make a plan

Qayta söraş
Спросить ещё раз
Ask again

%@, bir savol ≈ %@
%1, вопрос ≈ %2
%1, ≈ %2 a question

bir savol ≈ %@
вопрос ≈ %1
≈ %1 a question

≈ %@ · bu oy %@
≈ %1 · за месяц %2
≈ %1 · %2 this month

Kalit qöşiş…
Добавить ключ…
Add a key…

%@ kalitini öçiriş…
Удалить ключ %1…
Remove the %1 key…

%@ kaliti Keychainʼdan öçirilsinmi?
Удалить ключ %1 из Связки ключей?
Remove the %1 key from the Keychain?

Kalitni öçiriş
Удалить ключ
Remove Key

Kalit %@ hisobida qoladi. Uni butunlay bekor qiliş uçun hisob sahifasida öçiring.
Ключ останется в аккаунте %1. Чтобы отозвать его совсем, удалите его на странице аккаунта.
The key stays in your %1 account. To revoke it for good, delete it on the account page.

Çinni avval Macʼni körib çiqyapti
Сначала Çinni осматривает Mac
Çinni is looking over the Mac first

Mac holati ölçanyapti
Измеряю состояние Mac
Measuring how the Mac is doing

%@ öylayapti
%1 думает
%1 is thinking

%@ öylayapti, %@ soniya
%1 думает, %2 {2:секунда|секунды|секунд}
%1 is thinking, %2 {2:second|seconds}

%@ʼga şular ketadi
Вот что получит %1
This goes to %1

Oldin körsatilmagan %@ ta yangi qator bor. Keraksizini belgidan çiqaring.
Есть %1 {1:новая строка|новые строки|новых строк}, которых вы ещё не видели. Снимите отметку с лишнего.
There {1:is|are} %1 new {1:row|rows} you have not seen yet. Deselect anything you want to keep back.

Papka va ilova nomlari, hajmi, sanasi. Fayllarning içi ham, nomi ham yuborilmaydi. Keraksizini belgidan çiqaring.
Названия папок и приложений, размеры, даты. Ни содержимое, ни имена файлов не отправляются. Снимите отметку с лишнего.
Names of folders and apps, sizes, dates. Neither the contents nor the names of files are sent. Deselect anything you want to keep back.

Röyxat bilan köriş
Показать списком
Show as a list

Aynan matnini köriş
Показать точный текст
Show the exact text

Mac holatini ham qöşiş
Добавить состояние Mac
Add how the Mac is doing

Disk röyxatlarini ham qöşiş
Добавить списки с диска
Add the lists from the disk

%@ ta qator ketadi
Уйдёт %1 {1:строка|строки|строк}
%1 {1:row goes|rows go} out

%@ tadan %@ tasi
%2 из %1
%2 of %1

Yuboriş
Отправить
Send

Papkalar hajmi
Размеры папок
Folder sizes

Mac holati
Состояние Mac
How the Mac is doing

Har savolga qöşiladigan yöriqnoma
Инструкция, которая добавляется к каждому вопросу
The instructions added to every question

Kalit Keychainʼda topilmadi. Uni qaytadan qöying.
Ключа нет в Связке ключей. Вставьте его заново.
The key is not in the Keychain. Paste it again.

macOS kalitni Keychainʼga yozişga ruxsat bermadi.
macOS не разрешила записать ключ в Связку ключей.
macOS did not let the key be saved to the Keychain.

Yangi savol
Новый вопрос
New question

Yana nima deysiz?
Что ещё скажете?
Anything else?

Reja röyxatda yöq %@ ta narsani ham tilga oldi. Çinni ularni olib taşladi.
В плане было %1 {1:пункт|пункта|пунктов}, которых нет в списке. Çinni их убрал.
The plan named %1 {1:thing|things} that {1:was|were} not on the list. Çinni left {1:it|them} out.

Bajarildi
Сделано
Done

Hozir %@ böş, maqsad %@
Сейчас свободно %1, цель %2
%1 free now, goal %2

Maqsadga yetadi
Цели хватает
Enough for the goal

Yana %@ kerak
Нужно ещё %1
%1 more needed

Yopildi
Закрыто
Closed

Töxtadi
Остановлен
Stopped

Bitta fayl
Один файл
One file

%@ fayl
Файл %1
%1 file

Yana %@ tasi, bexatar
Ещё %1, безопасно
%1 more, safe

Yana %@ tasi, körib çiqiladi
Ещё %1, нужно посмотреть
%1 more, need a look

Yana %@ ta ilova
Ещё %1 {1:приложение|приложения|приложений}
%1 more {1:app|apps}

Bir neça marta saqlangan %@ ta fayl
%1 {1:файл сохранён|файла сохранены|файлов сохранено} несколько раз
%1 {1:file|files} saved more than once

Protsessor, xotira va batareya holati
Процессор, память и батарея
Processor, memory and battery

%@ bu kalitni qabul qilmadi. U eskirgan yoki öçirilgan bölişi mumkin.
%1 не принимает этот ключ. Возможно, он истёк или удалён.
%1 did not accept this key. It may have expired or been deleted.

%@ hisobida pul qolmagan. Uni saytida töldiriş mumkin.
На счёте %1 закончились деньги. Пополнить его можно на сайте.
Your %1 account is out of credit. You can add more on its website.

%@ hisobida belgilangan xarajat çegarasiga yetildi.
Достигнут лимит расходов, заданный в аккаунте %1.
The spending limit set in your %1 account has been reached.

Savollar juda tez-tez ketdi. Bir daqiqadan keyin urinib köring.
Слишком много вопросов подряд. Попробуйте через минуту.
Too many questions at once. Try again in a minute.

%@ ruxsat bermadi: kalitning huquqi yetmaydi yoki xizmat bu mamlakatda işlamaydi.
%1 отказывает в доступе: у ключа не хватает прав или сервис не работает в этой стране.
%1 refused access: the key lacks permission or the service does not work in this country.

Bu model kalitingiz uçun oçilmagan. Boşqasini tanlang.
Эта модель недоступна для вашего ключа. Выберите другую.
This model is not available to your key. Choose another one.

Bu kalit bitta workspaceʼga boğlanmagan. Kalitni aniq bir workspace uçun yarating.
Ключ не привязан к одному workspace. Создайте ключ для конкретного workspace.
This key does not belong to one workspace. Create a key for a specific workspace.

Yuborilayotgan röyxat juda uzun. Bir qismini belgidan çiqaring.
Список для отправки слишком длинный. Снимите часть отметок.
The list to send is too long. Deselect part of it.

%@ hozir band. Bir daqiqadan keyin urinib köring.
%1 сейчас перегружен. Попробуйте через минуту.
%1 is busy right now. Try again in a minute.

Internetga ulanib bölmadi.
Нет соединения с интернетом.
Could not reach the internet.

%@ javob bermay qoldi. Qayta söraş mumkin.
%1 перестал отвечать. Можно спросить ещё раз.
%1 stopped answering. You can ask again.

%@ bu savolga javob berişni istamadi. Uni boşqaça yozib köring.
%1 не стал отвечать на этот вопрос. Попробуйте сформулировать иначе.
%1 declined to answer this question. Try wording it differently.

Javob oxirigaça yetib kelmadi. Savolni torroq qilib köring.
Ответ пришёл не до конца. Попробуйте задать вопрос поуже.
The answer did not arrive in full. Try a narrower question.

Javob çala keldi. Qayta söraş mumkin, u alohida hisoblanadi.
Ответ пришёл неполным. Можно спросить ещё раз, это считается отдельно.
The answer came back broken. You can ask again; it is billed separately.

%@ xato qaytardi (%@).
%1 вернул ошибку (%2).
%1 returned an error (%2).

Eski suhbatlar
Старые чаты
Old chats

Yordamçi agentlar yozuvlari
Записи агентов-помощников
Helper agent logs

Vaqtinça fayllar
Временные файлы
Temporary files

Keş va eski versiyalar
Кэш и старые версии
Caches and old versions

Modellar va muhitlar
Модели и среды
Models and environments

Eski versiya, örniga yangisi kelgan
Старая версия, есть более новая
Old version, a newer one is here

Claude Code (Claude ilovasida)
Claude Code (в приложении Claude)
Claude Code (in the Claude app)

Claude Code (Cowork uçun)
Claude Code (для Cowork)
Claude Code (for Cowork)

Claude özgartirgan fayllarning avvalgi nusxalari, rewind uçun
Прежние копии файлов, которые менял Claude, для rewind
Earlier copies of files Claude changed, for rewind

Claude Code: fayllar tarixi
Claude Code: история файлов
Claude Code: file history

opencode özgarişlarni qaytariş uçun saqlagan nusxalar
Копии, по которым opencode отменяет изменения
Copies opencode keeps to undo changes

opencode: fayllar tarixi
opencode: история файлов
opencode: file history

Windsurf brauzeri
Браузер Windsurf
Windsurf browser

Codex işlatadigan dasturlar, kerak bölsa qayta yuklanadi
Программы для Codex, при необходимости скачаются заново
Programs Codex uses, downloaded again when needed

Codex muhiti
Среда Codex
Codex environment

ModelScope modellari
Модели ModelScope
ModelScope models

Whisper modellari
Модели Whisper
Whisper models

%@ keşi
Кэш %1
%1 cache

%@ ta suhbat, 30 kundan beri tegilmagan. Öçsa, qaytib kirib bölmaydi
%1 {1:чат|чата|чатов}, не трогали 30 дней. После удаления открыть не получится
%1 {1:chat|chats}, untouched for 30 days. Cannot be opened once gone

%@ ta suhbatdan. Suhbatlarning özi joyida qoladi
Из %1 {1:чата|чатов|чатов}. Сами чаты останутся на месте
From %1 {1:chat|chats}. The chats themselves stay

%@ ta suhbatdan qolgan, kamida 3 kundan beri tegilmagan
Остались от %1 {1:чата|чатов|чатов}, не трогали минимум 3 дня
Left by %1 {1:chat|chats}, untouched for at least 3 days

Içida repozitoriy bor, avval körib çiqing
Внутри есть репозиторий, сначала посмотрите
Has a repository inside, look at it first

Yaqinda işlatilgan, suhbat davom etayotgan bölişi mumkin
Использовали недавно, чат может ещё идти
Used lately, the chat may still be going on

Boşqa %@ ta loyiha
Ещё %1 {1:проект|проекта|проектов}
%1 more {1:project|projects}

uy papkasi
домашняя папка
home folder

Claude Cowork muhiti
Среда Claude Cowork
Claude Cowork environment

Suhbatlar joyida qoladi. Cowork oçilsa, taxminan 2 GB qayta yuklanadi
Чаты останутся. При запуске Cowork скачается около 2 ГБ
Chats stay. Opening Cowork downloads about 2 GB again

boşqa model ham şu fayllardan foydalanadi
эти файлы нужны и другой модели
another model needs these files too

Hammasi
Всё
All

Laganim
Моя тарелка
My Plate

%@ %@
%1 %2
%1 %2

Rişton
Риштанский
Rishtan

Ğijduvon
Гиждуванский
Gijduvan

Xorazm
Хорезмский
Khorezm

Şahrisabz
Шахрисабзский
Shahrisabz

Rişton kulollari ranglarida: lojuvard, firuza va jigarrang.
В цветах риштанских гончаров: кобальт, бирюза и коричневый.
In the colours of Rishtan potters: cobalt, turquoise and brown.

Ğijduvon kulollari ranglarida: töq jigarrang, yaşil va sariq.
В цветах гиждуванских гончаров: тёмно-коричневый, зелёный и жёлтый.
In the colours of Gijduvan potters: dark brown, green and yellow.

Xorazm kulollari ranglarida: töq kök, havorang va firuza.
В цветах хорезмских гончаров: синий, голубой и бирюза.
In the colours of Khorezm potters: deep blue, light blue and turquoise.

Şahrisabz kulollari ranglarida: qizil, sariq va kök.
В цветах шахрисабзских гончаров: красный, жёлтый и синий.
In the colours of Shahrisabz potters: red, yellow and blue.

anori
гранат
pomegranate

bodomi
миндаль
almond

qalampiri
перец
pepper

lolasi
тюльпан
tulip

qöçqoragi
бараний рог
ram’s horn

atirguli
розан
rose

paxtasi
хлопок
cotton

Anor
Гранат
Pomegranate

Bodom
Миндаль
Almond

Qalampir
Перец
Pepper

Lola
Тюльпан
Tulip

Qöçqorak
Бараний рог
Ram’s horn

Atirgul
Розан
Rose

Paxta
Хлопок
Cotton

Tökinlik belgisi
Знак изобилия
A sign of plenty

Uzoq umr va salomatlik
Долгая жизнь и здоровье
Long life and health

Yomonlikdan asraydi
Оберегает от зла
Keeps evil away

Poklik belgisi
Знак чистоты
A sign of purity

Kuç va jasorat
Сила и смелость
Strength and courage

Tinçlik va gözallik
Мир и красота
Peace and beauty

Özbek çinnisining taniş guli
Знакомый узор узбекской посуды
The well-known flower of Uzbek china

Islimi
Ислими
Islimi

Ilon izi
Змеиный след
Snake trail

Zanjira
Цепочка
Chain

Tölqin
Волна
Wave

Marjon
Бусы
Beads

Panjara
Панджара
Lattice

Uzluksiz ösadigan novda
Побег, который растёт без конца
A shoot that never stops growing

Yomon közdan asraydi
Оберегает от сглаза
Guards against the evil eye

Bir-biriga örilgan halqalar
Сплетённые кольца
Rings woven together

Aylanib oqadigan suv
Вода, бегущая по кругу
Water running in a circle

Ipga tizilgan munçoq
Бусины на нити
Beads on a thread

Ganç derazalardagi töqima
Плетение резных окон из ганча
The weave of carved plaster windows

Girih
Гирих
Girih

Gulbarg
Лепестки
Petals

Quyoş
Солнце
Sun

Mehrob
Михраб
Mihrab

Kosagul
Цветок в чаше
Bowl flower

Yulduz
Звезда
Star

Boşi ham, oxiri ham yöq tugun
Узел без начала и конца
A knot with no beginning and no end

Bir-birini quçgan doiralar
Круги, обнявшие друг друга
Circles that embrace

Ortadan taralgan nurlar
Лучи из самой середины
Rays from the centre

Aylana turgan ravoqlar
Арки, вставшие в круг
Arches standing in a ring

Qatma-qat oçilgan gul
Цветок, раскрытый слой за слоем
A flower open layer by layer

Kökdagi eng yoruğ nuqta
Самая яркая точка неба
The brightest point in the sky

Kurtak
Росток
Sprout

Barg
Лист
Leaf

Ğunça
Бутон
Bud

Gul
Цветок
Flower

Zarhal
Позолота
Gold

Öz naqşingiz çang ostida
Ваш узор под слоем пыли
Your pattern is under the dust

Öz naqşingiz\nçang ostida
Ваш узор\nпод слоем пыли
Your pattern is\nunder the dust

Har bir Macʼning öz lagani bor: %@ milliondan ortiq naqşdan biri. Sizniki birinçi tozalaşdan keyin yuzaga çiqadi, disk toza turgani sari gullaydi.
У каждого Mac своя тарелка: один узор из более чем %1 {1:миллиона|миллионов|миллионов}. Ваш появится после первой очистки и будет цвести, пока на диске чисто.
Every Mac has a plate of its own: one pattern out of more than %1 million. Yours appears after the first cleanup and blooms while the disk stays clean.

çang bosyapti
покрывается пылью
gathering dust

%@ toza kun
%1 {1:чистый день|чистых дня|чистых дней}
%1 clean {1:day|days}

kurtak çiqardi
пошли ростки
sprouting

Disk tölgani sari laganni çang bosyapti, gullari yumildi. Tozalansa, yana oçiladi.
Диск заполняется, тарелка покрывается пылью, цветы закрылись. После очистки они раскроются снова.
The disk is filling up, so the plate gathers dust and its flowers have closed. Clean up and they open again.

%@ toza kun yiğildi. Lagan töliq gulladi va zarhal bilan bezaldi.
%1 {1:чистый день|чистых дня|чистых дней} за плечами. Тарелка расцвела целиком и украшена позолотой.
%1 clean {1:day|days} so far. The plate is in full bloom and trimmed with gold.

Kurtaklar çiqdi. Disk toza tursa, naqş kundan kunga ösadi.
Появились первые ростки. Пока на диске чисто, узор растёт день за днём.
The first sprouts are out. While the disk stays clean, the pattern grows day by day.

%@ toza kun yiğildi. Yana %@ kundan keyin: %@.
%1 {1:чистый день|чистых дня|чистых дней} за плечами. Ещё через %2 {2:день|дня|дней}: %3.
%1 clean {1:day|days} so far. In %2 more {2:day|days}: %3.

Laganingizning naqşi çiqdi: %@.
Проявился узор вашей тарелки: %1.
Your plate’s pattern has come through: %1.

Köriş
Посмотреть
Take a look

Ulaşiş
Поделиться
Share

Qisqa video
Короткое видео
Short video

Yuboriş…
Отправить…
Send…

Saqlaş…
Сохранить…
Save…

Olindi
Скопировано
Copied

Video tayyorlanmoqda
Видео готовится
Making the video

Video çiqmadi. Rasmni yuborib köring.
Видео не получилось. Попробуйте отправить картинку.
The video didn’t work out. Try sending the picture.

Içida faqat lagan va uning nomi bor, Macʼingiz va fayllaringiz haqida heç narsa yöq.
Внутри только тарелка и её название, ничего о вашем Mac и файлах.
It holds only the plate and its name, nothing about your Mac or files.

Macʼimning öz lagani
Тарелка моего Mac
My Mac’s own plate

Macʼimning öz lagani. %@ toza kun.
Тарелка моего Mac. %1 {1:чистый день|чистых дня|чистых дней}.
My Mac’s own plate. %1 clean {1:day|days}.

Muzlatgiç
Морозилка
Freezer

Eski loyihalar\nmuzda kutadi
Старые проекты\nждут во льду
Old projects\nwait on ice

Uzoq tegilmagan loyihalar siqilib, bitta faylga joylanadi. Git tarixi va saqlanmagan işlar aynan qoladi, kerak bölganda loyiha bir bosişda joyiga qaytadi.
Проекты, которых давно не касались, сжимаются в один файл. История git и незаконченная работа остаются как есть, а когда проект понадобится, он вернётся на место одним нажатием.
Projects nobody has touched for a long time are pressed into a single file. Git history and unfinished work stay exactly as they are, and one click brings a project back to its place.

Bu yerda Çinni muzlatgan loyihalar turadi. Ularning asli diskda yöq, şuning uçun papkalarni öçirmang.
Здесь лежат проекты, замороженные Çinni. Оригиналов на диске нет, поэтому не удаляйте эти папки.
These are projects frozen by Çinni. The originals are no longer on the disk, so do not delete these folders.

Qaytariş: Çinni → Muzlatgiç → Qaytariş. Çinni bölmasa, .aar faylni ikki marta bosing, macOS uni özi oçadi.
Вернуть: Çinni → Морозилка → Вернуть. Без Çinni дважды щёлкните файл .aar, macOS откроет его сама.
To get one back: Çinni → Freezer → Bring back. Without Çinni, double-click the .aar file and macOS opens it by itself.

Yarim yildan beri tegilmagan
Не тронуты больше полугода
Untouched for half a year

Ikki oydan beri tegilmagan
Не тронуты больше двух месяцев
Untouched for two months

Siqişdan foyda yöq, içi allaqaçon siqilgan
Сжимать нет смысла, внутри всё уже сжато
Nothing to gain, its contents are already compressed

macOS undan özi foydalanadi: %@
Им пользуется сама macOS: %1
macOS itself uses it: %1

Boşqa loyiha uning git tarixiga tayanadi: %@
На его историю git опирается другой проект: %1
Another project relies on its git history: %1

Taşqarida uning nusxasi bor: %@
Снаружи есть его копия: %1
There is a copy of it outside: %1

iCloud bilan sinxronlanadi, boşqa qurilmalardan ham yöqolardi
Синхронизируется с iCloud и пропал бы с других устройств
Synced with iCloud, so it would vanish from other devices too

Öqib bölmaydigan fayl bor: %@
Есть файл, который нельзя прочитать: %1
A file cannot be read: %1

Boşqa foydalanuvçining fayli bor: %@
Есть файл другого пользователя: %1
A file belongs to another user: %1

Siqib bölmaydigan narsa bor: %@
Есть то, что нельзя упаковать: %1
Something in it cannot be packed: %1

Bir qismi boşqa diskda: %@
Часть лежит на другом диске: %1
Part of it is on another disk: %1

Bir qismi faqat iCloudʼda: %@
Часть есть только в iCloud: %1
Part of it is only in iCloud: %1

Tizim qulflagan fayl bor: %@
Есть файл, закрытый системой: %1
A file is locked by the system: %1

Diskda joy yetmadi
На диске не хватило места
Not enough room on the disk

Şu orada özgargan, şuning uçun tegilmadi
За это время изменился, поэтому не тронут
It changed in the meantime, so it was left alone

Muzdagi nusxa şikastlangan, unga tegilmadi
Замороженная копия повреждена, она оставлена как есть
The frozen copy is damaged and was left as it is

Nusxa aslidan farq qildi: %@
Копия отличается от оригинала: %1
The copy differs from the original: %1

Muzlatgiç hozir band, birozdan keyin urinib köring
Морозилка сейчас занята, попробуйте чуть позже
The freezer is busy, try again in a moment

Töxtatildi
Остановлено
Stopped

Papkadagi loyiha muzdagidan farq qiladi, şuning uçun nusxa joyida qoldi
Проект в папке отличается от замороженного, поэтому копия осталась
The project in the folder differs from the frozen one, so the copy stays

Muzlatadigan loyiha yöq
Замораживать нечего
Nothing to freeze

Git yoki loyiha fayli bor, 5 MB dan katta papkalar qidirildi.
Искали папки больше 5 МБ с git или файлом проекта.
Looked for folders over 5 MB with git or a project file.

Uzoq vaqt oçilmaganlarini topib, qança joy böşaşini aytaman.
Найду те, что давно не открывали, и скажу, сколько места освободится.
I will find those not opened for long and say how much room they would free.

siqilsa, %@ böladi
после сжатия %1
%1 once pressed

Avval %@ böş joy kerak: nusxa asli turganda yoziladi
Сначала нужно %1 свободного места: копия пишется, пока оригинал ещё на месте
First %1 of free space is needed: the copy is written while the original is still there

Muzlatiş
Заморозить
Freeze

%@ ta loyiha muzlatilsinmi?
Заморозить %1 {1:проект|проекта|проектов}?
Freeze %1 {1:project|projects}?

Loyiha siqilib, bitta faylga joylanadi: git tarixi, saqlanmagan işlar, ruxsatlar va havolalar bilan.
Проект сжимается в один файл вместе с историей git, незаконченной работой, правами и ссылками.
The project is pressed into one file, with its git history, unfinished work, permissions and links.

Fayl diskdan qayta öqiladi va asli bilan baytma-bayt soliştiriladi.
Файл заново читается с диска и сверяется с оригиналом байт за байтом.
The file is read back from the disk and compared with the original byte by byte.

Faqat hammasi mos kelsa, asli Savatga köçadi. Farq çiqsa, unga tegilmaydi.
Только если всё совпало, оригинал уходит в Корзину. Если есть отличие, его не трогают.
Only if everything matches does the original go to the Trash. If anything differs, it is left alone.

Muzladi
Заморожено
Frozen

Töxtatilmoqda
Останавливается
Stopping

%@ tadan %@-loyiha
Проект %2 из %1
Project %2 of %1

Köz yugurtirilmoqda
Осматривается
Looking it over

Siqilmoqda, asliga hali tegilmadi
Сжимается, оригинал ещё не тронут
Compressing, the original is untouched so far

Asli bilan soliştirilmoqda
Сверяется с оригиналом
Comparing with the original

Asli Savatga köçmoqda
Оригинал уходит в Корзину
Moving the original to the Trash

Heç narsa muzlatilmadi
Ничего не заморожено
Nothing was frozen

Muz yana bir tekşirilmoqda
Лёд проверяется ещё раз
Checking the ice once more

%@ ta loyiha: %@ edi, muzda %@.
%1 {1:проект|проекта|проектов}: было %2, во льду %3.
%1 {1:project|projects}: %2 before, %3 on ice.

Soliştiriş va ortiqça nusxani oliş
Сверить и убрать лишнюю копию
Compare and remove the extra copy

Yangi joyga qöyildi: %@
Положен в новое место: %1
Put in a new place: %1

Joyiga qaytdi: %@
Снова на месте: %1
Back in its place: %1

Eski joyida şu nomli papka turibdi
На старом месте есть папка с этим именем
A folder of that name stands in its old place

Soliştirilmoqda
Сверяется
Comparing

Eritilmoqda
Оттаивает
Thawing

Muzda: %@
Во льду: %1
On ice: %1

Qaytariş
Вернуть
Bring back

Fayl yöli juda uzun: %@
Слишком длинный путь к файлу: %1
The path to a file is too long: %1

Faylning ruxsatlari uni qayta yaratişga yöl qöymaydi: %@
Права файла не дают создать его заново: %1
The permissions of a file do not let it be made anew: %1

Asl papka Savatda qoldi, uni Finderʼda joyiga qaytaring
Оригинал остался в Корзине, верните его на место в Finder
The original is still in the Trash, put it back in Finder

Bir narsaga qaraş kerak
Нужно ваше внимание
Something needs a look

Disk tarixi
История диска
Disk history

Disk nega\ntölib qoldi?
Почему диск\nзаполнился?
Why did my\ndisk fill up?

Oxirgi 30 kun fayllar diskka tuşgan sanadan tiklanadi, keyin Çinni har kunni özi yozib boradi: kim, qaysi kuni, qança joy oldi. Heç narsa öçmaydi.
Последние 30 дней восстановятся по датам, когда файлы попали на диск. Дальше Çinni сам записывает каждый день: кто, когда и сколько места занял. Ничего не удаляется.
The last 30 days are restored from the dates files reached the disk. After that Çinni writes down each day by itself: who took how much, and when. Nothing is deleted.

Oxirgi haftada kim qöşdi
Кто прибавил за неделю
Who added most this week

Kim qöşganini köriş
Кто занял место
See who added it

Disk tölişidan oldin ogohlantirsin
Предупредить, пока диск не заполнился
Warn me before the disk is full

Yakşanba kuni
В воскресенье
On Sunday

Duşanba kuni
В понедельник
On Monday

Seşanba kuni
Во вторник
On Tuesday

Çorşanba kuni
В среду
On Wednesday

Payşanba kuni
В четверг
On Thursday

Juma kuni
В пятницу
On Friday

Şanba kuni
В субботу
On Saturday

%@ kuni
%1
On %1

bugun, %@
сегодня, %1
today, %1

yakşanba
воскресенье
Sunday

duşanba
понедельник
Monday

seşanba
вторник
Tuesday

çorşanba
среда
Wednesday

payşanba
четверг
Thursday

juma
пятница
Friday

şanba
суббота
Saturday

iPhone nusxalari
Копии iPhone
iPhone backups

Fotolar
Фото
Photos

Mail
Почта
Mail

Messages
Сообщения
Messages

Xotiraga siğmagani
Не поместилось в память
Didn’t fit in memory

Mayda narsalar
Мелочи
Small things

AI agentlar oçgan nusxalar
Копии проектов, созданные ИИ-агентами
Copies made by AI agents

macOS xotiradan diskka köçirgan qism
То, что macOS перенесла из памяти на диск
What macOS moved from memory to the disk

Bir neça nusxa birga işlatadigan joy
Место, общее для нескольких копий
Space that several copies share

Yangilanişlar, vaqtinçalik fayllar va oçilmaydigan papkalar
Обновления, временные файлы и закрытые папки
Updates, temporary files and folders that cannot be opened

Har biri 20 MB dan kiçik özgarişlar
Изменения меньше 20 МБ каждое
Changes smaller than 20 MB each

%@ %@\n%@ yozgan
%1 записано\n%3: %2
%1 %2\nwrote %3

%@ %@\n%@ qöşdi
%1 прибавилось\n%3: %2
%1 %2\nadded %3

%@ %@\nqöşildi: %@
%1 прибавилось\n%2: %3
%1 %2\nwas added: %3

Oxirgi %@ kunda %@\nqöşildi: %@
За {1:последний|последние|последние} %1 {1:день|дня|дней}\n+%2: %3
In the last %1 {1:day|days}\n%2 was added: %3

Oxirgi kunlarda\nkatta özgariş yöq
За последние дни\nбольших перемен нет
No big changes\nin recent days

Kuniga örtaça %@ qöşilyapti. Şunday ketsa, disk %@ kundan keyin, %@ kuni töladi.
В среднем прибавляется %1 в день. При таком темпе диск заполнится через %2 {2:день|дня|дней}, %3.
About %1 is added a day. At this pace the disk is full in %2 {2:day|days}, on %3.

%@, disk töladi
%1, диск полон
%1, disk full

Hamma kunlar
Все дни
All days

Bu kuni sezilarli özgariş bölmagan
В этот день заметных перемен не было
Nothing much changed on this day

eng köpi %@ kuni
больше всего %1
most on %1

%@gaça tiklangan
до %1 восстановлено
restored up to %1

%@gaça bölgan kunlar fayllar diskka tuşgan sanadan tiklandi. Undan oldin öçirilganlari körinmaydi, keyingi kunlar esa aniq ölçanadi.
Дни до %1 восстановлены по датам, когда файлы попали на диск. Удалённое раньше не видно, а следующие дни измеряются точно.
Days before %1 were restored from the dates files reached the disk. What was deleted earlier is not visible; later days are measured exactly.

Bugungi holat ölçanyapti
Измеряем сегодняшний день
Measuring today

Diskning oxirgi %@ kuni
{1:Последний|Последние|Последние} %1 {1:день|дня|дней} диска
The disk’s last %1 {1:day|days}

Bugun töladi
Заполнится сегодня
Full today

Disk nega töldi
Почему диск заполнился
Why the disk filled up

Disk %@ kunda töladi
Места хватит на %1 {1:день|дня|дней}
Disk full in %1 {1:day|days}

Disk bugun töladi
Диск заполнится сегодня
Disk full today

Har kuni yozib borsin
Записывать каждый день
Write down every day

Ikki hafta qolganda bitta xabar keladi: neça kun qolgani va kim eng köp joy olayotgani. Haftasiga köpi bilan bir marta.
Когда останется две недели, придёт одно уведомление: сколько дней осталось и кто занимает больше всего. Не чаще раза в неделю.
One notice when two weeks are left: how many days remain and who takes the most space. Once a week at most.

Kuniga bir marta diskni jimgina ölçaydi. Yozuv faqat şu Macʼda turadi, içida papka nomlari va hajmlari bor.
Раз в день тихо измеряет диск. Запись хранится только на этом Mac, в ней имена папок и их размеры.
Measures the disk quietly once a day. The record stays on this Mac only and holds folder names and their sizes.

Kuniga örtaça %@ qöşilyapti. Kim qöşayotganini körsataman.
В среднем прибавляется %1 в день. Покажу, кто занимает место.
About %1 is added a day. I’ll show you who is adding it.

Kuniga örtaça %@ qöşilyapti. Oxirgi haftada eng köpi: %@, %@.
В среднем прибавляется %1 в день. Больше всего за неделю: %2, %3.
About %1 is added a day. Most this week: %2, %3.

Fikr
Отзыв
Feedback

Fikr bildiriş
Оставить отзыв
Send feedback

Fikr bildiriş…
Оставить отзыв…
Send Feedback…

Fikringizni yozing
Напишите, что думаете
Tell me what you think

Xato
Ошибка
Bug

Taklif
Идея
Idea

Boşqa gap
Другое
Something else

Nima qilayotgan edingiz va nima bölib qoldi?
Что вы делали и что пошло не так?
What were you doing, and what went wrong?

Nima qöşilsa yoki özgarsa, sizga qulay bölardi?
Что добавить или изменить, чтобы вам было удобнее?
What could be added or changed to make it easier for you?

Nima yoqdi, nima tuşunarsiz, nima ortiqça?
Что понравилось, что непонятно, что лишнее?
What do you like, what is unclear, what is too much?

Xabar matni
Текст сообщения
Message text

Bu qatorlarsiz yuboriş
Отправить без этих строк
Send without these lines

Bu qatorlarni ham qöşiş
Добавить и эти строки
Add these lines too

Bölim: %@
Раздел: %1
Section: %1

Töliq disk ruxsati bor
Полный доступ к диску есть
Has full disk access

Töliq disk ruxsati aniqlanmadi
Полный доступ к диску: не удалось определить
Full disk access could not be determined

Fikringiz yetib bordi
Ваш отзыв дошёл
Your feedback has arrived

Rahmat! Javob oliş yoki ekran rasmini körsatiş uçun Telegramda davom eting. Ismingiz faqat şunda körinadi.
Спасибо! Чтобы получить ответ или показать снимок экрана, продолжите в Telegram. Только тогда будет видно ваше имя.
Thank you! To get an answer or show a screenshot, continue in Telegram. Your name is seen only then.

Xato, taklif yoki savol: hammasini Çinni muallifi özi öqiydi.
Ошибка, идея или вопрос: всё читает сам автор Çinni.
A bug, an idea or a question: the author of Çinni reads them all.

Xabar aynan şu körinişda ketadi. Ismingiz, fayl va papka nomlari qöşilmaydi.
Уйдёт ровно то, что вы видите: без вашего имени и без имён файлов.
Sent exactly as you see it, without your name or any file names.

Matn %@ harfga uzun. Biroz qisqartiring.
Текст длиннее на %1 {1:символ|символа|символов}. Сократите его немного.
The text is %1 {1:character|characters} too long. Shorten it a little.

Internetga ulanib bölmadi. Matn joyida turibdi, keyinroq yana yuboring.
Нет связи с интернетом. Текст на месте, отправьте его позже.
Could not reach the internet. Your text is still here, send it again later.

Hozir qabul qilinmadi. Matn joyida turibdi, bir daqiqadan keyin yana yuboring.
Отправить не удалось. Текст на месте, попробуйте через минуту.
Could not send it just now. Your text is still here, try again in a minute.

Telegramda davom etiş
Продолжить в Telegram
Continue in Telegram

Yuborilmoqda
Отправляется
Sending

Macʼingiz\nçinnidek toza bölsin
Пусть Mac сияет,\nкак фарфор
A Mac as clean\nas porcelain

Joy olgan narsani topadi
Находит, что занимает место
Finds what takes up room

Avval sizdan söraydi
Сначала спрашивает вас
Asks you first

Fayllaringiz Macʼda qoladi
Файлы остаются на Mac
Your files stay on your Mac

Birinçi tekşiruv
Первая проверка
First check

Ruxsat beriş
Дать доступ
Allow access

Savatda hali narsa bor
В Корзине ещё что-то осталось
Some things are still in the Trash

%@ Savatda turibdi, joyi hali böşamagan
%1 лежит в Корзине, место ещё не освободилось
%1 still in the Trash, its space is not free yet

Röyxatni köriş
Показать список
Show the list

Qayta uriniş
Попробовать снова
Try again

Ularga tegilmadi. Sababi har birining tagida yozilgan.
Они не тронуты. Причина указана под каждым.
They were not touched. The reason is under each one.

%@ tasini özingiz tanlagansiz
Выбрано вами: %1
%1 chosen by you

%@ tanlangan
выбрано %1
%1 selected

Hammasi toza
Всё чисто
All clean

Bu yer toza
Здесь чисто
Nothing to clean here

bugun %@ da tekşirilgan
проверено сегодня в %1
scanned today at %1

keça %@ da tekşirilgan
проверено вчера в %1
scanned yesterday at %1

%@, %@ da tekşirilgan
проверено %1 в %2
scanned %1 at %2

Kattasi oldin
Сначала крупные
Largest first

Eskisi oldin
Сначала старые
Oldest first

Nomi böyiça
По имени
By name

Suratlar
Картинки
Pictures

Musiqa va ovoz
Музыка и звук
Music and sound

Arxivlar
Архивы
Archives

Örnatiş fayllari va disk obrazlari
Установщики и образы дисков
Installers and disk images

Ilovalar va virtual kompyuterlar
Приложения и виртуальные машины
Apps and virtual machines

Oçmasdan köriş
Просмотреть
Quick Look

Oçmasdan köriş (böş joy tugmasi)
Просмотреть (пробел)
Quick Look (space bar)

Belgilaş
Отметить
Tick

Yölini nusxalaş
Скопировать путь
Copy path

Qoldiqlarni yaşiriş
Скрыть остатки
Hide leftovers

Belgilasangiz, şu yerda çiqadi.
Отметьте что‑нибудь, и оно появится здесь.
Tick something and it will show up here.

olinmaydi
останется
stays

%@ öçirilsinmi?
Удалить %1?
Uninstall %1?

%@ ta ilova öçirilsinmi?
Удалить приложения: %1?
Uninstall %1 apps?

Ilova qoldiqlari bilan Savatga köçadi, u yerdan qaytarsa böladi.
Приложение и его остатки переедут в Корзину, оттуда их можно вернуть.
The app and its leftovers move to the Trash. You can put them back from there.

%@ öçirildi
%1 удалено
%1 uninstalled

%@ ta ilova öçirildi
Удалено приложений: %1
%1 apps uninstalled

Qoldiqlar öçirildi
Остатки удалены
Leftovers removed

Öçiriş
Удалить
Uninstall

Ilovada saqlangan maʼlumotlar
Данные, сохранённые в приложении
Data saved in the app

Ilova sozlamalari
Настройки приложения
App settings

Iş yozuvlari
Журналы работы
Activity logs

Özi işga tuşadigan qismi
Часть, которая запускается сама
Part that starts by itself

Ilovaning özi
Само приложение
The app itself

Tekşiruv tugamagan
Проверка не закончена
Scan not finished

Hali tekşirilmagan
Ещё не проверялось
Not scanned yet

Iş davom etyapti
Работа идёт
Work in progress

Savatdan ham öçiriş…
Удалить и из Корзины…
Delete from the Trash too…

Mana bunday yozib köring:
Попробуйте написать так:
Try writing it like this:

Sozlamalar…
Настройки…
Settings…

Bölimlar
Разделы
Sections

Çinni bilan tanişiş
Знакомство с Çinni
Welcome to Çinni

AI agentlar, Dasturçi axlati va Muzlatgiç. Dastur yozmasangiz, kerak emas.
ИИ-агенты, Разработка и Морозилка. Если вы не пишете программы, они не нужны.
AI agents, Developer junk and Freezer. You don’t need them unless you write code.

Ekran tepasidagi kiçik lagan: disk, xotira, protsessor va batareya holati.
Маленькое блюдо вверху экрана: диск, память, процессор и батарея.
A small plate at the top of the screen: disk, memory, processor and battery.

Menyu qatori
Строка меню
Menu bar

Berilgan
Есть
Granted

Mac kabi
Как на Mac
Same as Mac

Yoruğ
Светлый
Light

Qoronği
Тёмный
Dark

Töliq disk ruxsati
Полный доступ к диску
Full disk access

Berilsa, macOS har papka uçun alohida söramaydi. Bermasangiz ham işlayveradi.
С ним macOS не спросит о каждой папке. Без него тоже всё работает.
With it macOS won’t ask about each folder. It works without it too.

Kalitni öçiriş…
Удалить ключ…
Delete the key…

Yordamçi öz Claude, OpenAI yoki Gemini kalitingiz bilan işlaydi. Kalitsiz ham Çinni töliq işlaydi.
Помощник работает с вашим ключом Claude, OpenAI или Gemini. Без ключа Çinni тоже работает полностью.
The assistant works with your own Claude, OpenAI or Gemini key. Çinni works fully without one.

Keyin Çinni sozlamalaridan qaytarsa böladi.
Вернуть можно в настройках Çinni.
You can bring it back in the Çinni settings.

Yana joy kerakmi?
Нужно ещё место?
Need more room?

Nomi, turi, hajmi va vaqti böyiça qidiradi
Ищет по имени, типу, размеру и дате
Searches by name, kind, size and date

Katta video, bir xil fayl, eski qoldiq
Большие видео, дубликаты, старые остатки
Big videos, duplicates, old leftovers

Fayllar oldin Savatga köçadi
Файлы сначала попадают в Корзину
Files move to the Trash first

Heç qayerga yuborilmaydi
Никуда не отправляются
Never sent anywhere

macOS kamroq söraydi
macOS будет реже спрашивать
macOS will ask less often

Harorat
Температура
Temperature

Faqat lagan
Только блюдо
Plate only

Yangilaniş bormi?
Есть обновления?
Any updates?

Disk tölişidan oldin
Пока диск не заполнился
Before the disk is full

Loyiha nusxalari yiğilsa
Если накопятся копии проектов
When project copies pile up

Kalitlar faqat şu Macʼda turadi
Ключи хранятся только на этом Mac
Keys stay on this Mac only

Disk nega töldi?
Почему диск заполнен?
Why is the disk full?

Asosiy
Основные
General

Kalitsiz ham Çinni töliq işlaydi
Çinni полностью работает и без ключа
Çinni works fully without a key too

Kalit oling
Возьмите ключ
Get a key

bir savol narxi
цена вопроса
per question

Şu yerga qöying
Вставьте сюда
Paste it here

Şu Macʼda turadi, faqat egasiga yuboriladi
Хранится на этом Mac, уходит только владельцу
Stays on this Mac, goes only to its issuer

Max obunasida bor
Входит в Max
Included with Max

Alohida tölanadi
Отдельная оплата
Paid separately

Tekin darajasi bor
Можно бесплатно
Has a free tier

Tahrir
Правка
Edit

Avtotöldiriş
Автозаполнение
AutoFill

Kontakt…
Контакт…
Contact…

Parollar…
Пароли…
Passwords…

Bank kartasi…
Кредитная карта…
Credit Card…

Emoji va belgilar
Эмодзи и символы
Emoji & Symbols

Aytib yozdiriş…
Начать диктовку…
Start Dictation…

Aytib yozdirişni töxtatiş
Остановить диктовку
Stop Dictation

Köriniş
Вид
View

Oyna
Окно
Window

Yordam
Справка
Help

Butun ekranga yoyiş
Перейти в полноэкранный режим
Enter Full Screen

Butun ekrandan çiqiş
Выйти из полноэкранного режима
Exit Full Screen

Hamma oynani yiğiştiriş
Убрать все окна в Dock
Minimize All

Hamma oynani kattalaştiriş
Изменить масштаб всех окон
Zoom All

Oldinga terib çiqiş
Разместить на переднем плане
Arrange in Front

Ekranni töldiriş
Заполнить
Fill

Ekran ortasiga
Поместить в центре
Center

Joyi va ölçami
Переместить и изменить размер
Move & Resize

Butun ekranda yonma-yon
Плитка на весь экран
Full Screen Tile

Oldingi ölçamga qaytariş
Вернуть к предыдущему размеру
Return to Previous Size

Ekranning yarmi
По краям
Halves

Oynalarni joylaş
Расставить
Arrange

Çapda
Слева
Left

Öngda
Справа
Right

Tepada
Вверху
Top

Pastda
Внизу
Bottom

Tepada çapda
Вверху слева
Top Left

Tepada öngda
Вверху справа
Top Right

Pastda çapda
Внизу слева
Bottom Left

Pastda öngda
Внизу справа
Bottom Right

Çapda va öngda
Слева и справа
Left & Right

Öngda va çapda
Справа и слева
Right & Left

Tepada va pastda
Вверху и внизу
Top & Bottom

Pastda va tepada
Внизу и вверху
Bottom & Top

Çapda va çoraklarda
Слева и по углам
Left & Quarters

Öngda va çoraklarda
Справа и по углам
Right & Quarters

Tepada va çoraklarda
Вверху и по углам
Top & Quarters

Pastda va çoraklarda
Внизу и по углам
Bottom & Quarters

Ekranning çap tomoni
Слева на экране
Left of Screen

Ekranning öng tomoni
Справа на экране
Right of Screen

Yonidagi oynani almaştiriş
Заменить окно-плитку
Replace Tiled Window

Oynani yonma-yonlikdan çiqariş
Удалить окно с переднего плана
Remove Window from Set

Çinni haqida
О приложении «Çinni»
About Çinni

Çinnini yaşiriş
Скрыть Çinni
Hide Çinni

Boşqalarini yaşiriş
Скрыть остальные
Hide Others

Hammasini körsatiş
Показать все
Show All

Çinnidan çiqiş
Завершить Çinni
Quit Çinni

Ortga qaytariş
Отменить
Undo

Qayta bajariş
Повторить
Redo

Qirqib oliş
Вырезать
Cut

Qöyiş
Вставить
Paste

Belgilanganni öçiriş
Удалить
Delete

Oynani yopiş
Закрыть окно
Close Window

Oynani yiğiştiriş
Убрать в Dock
Minimize

Oynani kattalaştiriş
Изменить масштаб
Zoom

Hammasini oldinga çiqariş
Все окна — на передний план
Bring All to Front

Xizmatlar
Службы
Services

Ekranning çoragi
По углам
Quarters

Çoraklarda
По углам
Quarters

Hamma oynani yopiş
Закрыть все
Close All

Savatdan öçirilmoqda
Удаляем из Корзины
Erasing from the Trash

%@ tadan %@ tasi öçdi
Удалено %2 из %1
%2 of %1 erased

Hozir: %@
Сейчас: %1
Now: %1

Hozirgi narsa tugagaç töxtaydi
Остановится, когда закончит текущее
Stops after the current item

Boşqa bölimga ötsangiz ham davom etadi
Продолжится, даже если перейти в другой раздел
Keeps going if you switch to another section

Töxtatildi. Qolgan %@ ta narsa Savatda turibdi
Остановлено. В Корзине осталось: %1
Stopped. %1 {1:item is|items are} still in the Trash

Böş joy: %@ edi, endi %@.
Свободно: было %1, стало %2.
Free space: %1 before, %2 now.

Iş hali tugamadi
Работа ещё не закончена
Still working

Çinni işni orqada tugatib, keyin özi yopiladi. Töxtatsangiz, hozirgi narsadan keyin yopiladi, qolganlariga tegilmaydi.
Çinni закончит в фоне и закроется. Если остановить, она закроется после текущего объекта и не тронет остальные.
Çinni can finish in the background and then quit. If you stop it, it quits after the current item and leaves the rest alone.

Tugatib çiqiş
Закончить и выйти
Finish and Quit

Töxtatib çiqiş
Остановить и выйти
Stop and Quit

Qolgan %@ ta narsa joyida turibdi
Осталось на месте: %1
%1 {1:item is|items are} still in place

Belgilaganlaringizdan %@ tasi öçgan yoki özgargan
Из отмеченного вами исчезло или изменилось: %1
%1 of the items you ticked {1:is|are} gone or changed

%@ tadan %@ tasi tayyor
Готово %2 из %1
%2 of %1 done

Hammasi oldingi joyiga qaytadi
Всё вернётся на прежнее место
Everything returns to where it was

%@ ta narsa joyiga qaytdi
Вернулось на место: %1
%1 {1:item is|items are} back in place

%@ tasi Savatda qoldi: örnida yangisi paydo bölgan
Осталось в Корзине: %1. На их месте уже есть новое
%1 stayed in the Trash: something new is in {1:its|their} place

%@ tasini qaytarib bölmadi, ular Savatda turibdi
Не удалось вернуть: %1. Осталось в Корзине
%1 could not be put back and {1:is|are} still in the Trash

Örnida yangisi paydo bölgan
На этом месте уже есть новое
Something new is in its place

%@ ortiqça
%1 лишнего
%1 can go

%@ kun tekşirilmagan
Без проверки %1 {1:день|дня|дней}
Not scanned for %1 {1:day|days}

Bugun tekşirilgan
Сегодня уже проверено
Scanned today

Siz tasdiqlamagunça heç narsa öçmaydi
Без вашего подтверждения ничего не удалится
Nothing is deleted until you confirm

Oxirgi natija
Прошлый результат
Last results

%@ Savatda
%1 в Корзине
%1 in the Trash

Savatda
в Корзине
in the Trash

toza
чисто
clean

%@ qoladi
остаётся %1
%1 stays

%@ ta loyiha
%1 {1:проект|проекта|проектов}
%1 {1:project|projects}

Joy hali böşamadi
Место ещё не освободилось
The space is not free yet

Joyni böşatiş
Освободить место
Free the space

Butunlay öçirilsinmi?
Удалить навсегда?
Delete for good?

%@ ta narsani qaytarib bölmaydi. Savatdagi boşqa fayllaringizga tegilmaydi.
Вернуть будет нельзя: %1. Другие ваши файлы в Корзине останутся.
%1 {1:item|items} cannot be brought back. Your other files in the Trash stay.

Ha, öçiriş
Да, удалить
Yes, delete

%@ böşadi
Освободилось %1
%1 freed

%@ bor, nimasi öçişini bölimlarda özingiz tanlaysiz
Есть ещё %1, что удалить, решаете вы в разделах
%1 is left, you choose what goes in the sections

Kub
Куб
Cube

Bu yerda heç narsa qolmadi
Здесь ничего не осталось
Nothing is left here

Sababi
По причине
By reason

Turi
По виду
By kind

Eskiligi
По давности
By age

Nomi
Название
Name

Oçilgan
Открывали
Opened

Işlatilgan
Использовали
Used

Hajmi
Размер
Size

“%@” topilmadi
«%1» не найдено
“%1” was not found

Hozir oçiq ilovalar
Открытые программы
Apps open now

Avval ilovani yoping
Сначала закройте программу
Close the app first

Qolgani
Остальное
The rest

Işi tugamagan yoki yaqinda oçilgan
Работа не закончена или открывали недавно
Unfinished or opened recently

Içida iş maʼlumotlari bölişi mumkin
Внутри могут быть рабочие данные
There may be work data inside

Bir yil içida oçilgan
Открывали за последний год
Opened within a year

Bir yildan beri oçilmagan
Не открывали больше года
Not opened for a year

Şu oyda oçilgan
Открывали в этом месяце
Opened this month

Şu oyda
За этот месяц
This month

Bir oydan eski
Старше месяца
Older than a month

Yarim yildan eski
Старше полугода
Older than half a year

Bir yildan eski
Старше года
Older than a year

Sanasi nomaʼlum
Дата неизвестна
Date unknown

Muzda
Во льду
On ice

muzda
во льду
on ice

qolmadi
не осталось
none left

Hajmi qisqargan, işi butun
Занимают меньше, работа цела
Smaller now, the work is intact

%@ böşagan
освободилось %1
%1 freed

%@ böşaydi
Освободится %1
%1 will be freed

%@ böşaşi mumkin
Можно освободить %1
%1 can be freed

%@ işlatilmayapti
Не используется %1
%1 not in use

%@ ni körib çiqing
Просмотрите %1
%1 to look through

%@ ni tozalasa böladi
Можно убрать %1
%1 can be cleaned

%@ ta eski loyiha muzlatilsa
Если заморозить %1 {1:старый проект|старых проекта|старых проектов}
By freezing %1 old {1:project|projects}

%@ ta loyiha muzda
Во льду %1 {1:проект|проекта|проектов}
%1 {1:project|projects} on ice

%@ topildi
Найдено %1
%1 found

%@, jami %@
%1, всего %2
%1, %2 in all

Bir xil fayllar qidirilmoqda
Ищу дубликаты
Looking for duplicates

Bir xil fayllarni ham qidiriş
Найти и дубликаты
Look for duplicates too

Katta fayllarni ham qidiriş
Найти и большие файлы
Look for large files too

Hammasi işlatilyapti
Всё используется
Everything is in use

Hammasi körib çiqildi
Всё просмотрено
All looked through

Loyihalar muzda qoladi, faqat Savatdagi asli öçadi
Проекты останутся во льду, удалятся только оригиналы в Корзине
The projects stay on ice, only the originals in the Trash go

Ruxsat bersangiz, bu yerda nima borligini aytaman
Дайте доступ, и я скажу, что здесь есть
Allow access and I will tell you what is here

Savatga
В Корзину
To the Trash

Tarix
История
History

Toza
Чисто
Clean

Boşqa
Другое
Other

Ekran va Zoom yozuvlari
Записи экрана и Zoom
Screen and Zoom recordings

Örnatuvçi fayllar
Установщики
Installers

Tugagan işlar
Законченные работы
Finished work

Eski versiyalar
Старые версии
Old versions

Yiğiş natijalari
Результаты сборки
Build results

Paketlar
Пакеты
Packages

Uzoq oçilmaganlar
Давно не открывали
Not opened for long

Bir xil nusxalar
Одинаковые копии
Identical copies

Yarim yil oçilmagan
Полгода не открывали
Unopened for half a year

Bir oy oçilmagan
Месяц не открывали
Unopened for a month

Yarim yil tegilmagan
Полгода не трогали
Untouched for half a year

Ikki oy tegilmagan
Два месяца не трогали
Untouched for two months

Ilova özi qayta yaratadi
Программа создаст их заново
The app makes them again

Öçirilsa, qaytib kelmaydi
После удаления не вернуть
Once deleted, they do not come back

Örniga yangisi kelgan
Уже есть новее
Newer ones have taken their place

Eskirgan yoki özi qayta yaratiladi
Устарели или создаются заново
Outdated or made again when needed

Dastur özi qayta yaratadi
Среда создаст их заново
The tools make them again

Tizimi bu Macʼda yöq
Их системы на этом Mac нет
Their system is not on this Mac

3 oydan beri oçilmagan
Не открывали 3 месяца
Not opened for 3 months

Har biridan bittasi joyida qoladi
Одна из каждых остаётся на месте
One of each stays where it is

Ilovasi allaqaçon örnatilgan
Программа уже установлена
The app is installed already

Oxirgi oçilgan kuniga qarab
По дню последнего открытия
By the day they were last opened

Muzlatilsa, şunça joy böşaydi
Столько места освободит заморозка
This much room comes back by freezing
"""#
}
