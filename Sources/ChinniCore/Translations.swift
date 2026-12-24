import Foundation

/// Russian and English for every Uzbek text in the code. `TranslationTests` fails when one is missing.
/// Three lines each: the Uzbek exactly as in the code with `%@` for a value, then Russian, then English.
/// `%1` is the first value; `{1:файл|файла|файлов}` and `{1:file|files}` choose the form that goes with it.
///
/// Words kept the same everywhere: Savat is "Корзина" and "Trash"; bexatar is "безопасно" and "safe"; keş "кэш", "cache";
/// jurnal "журнал", "log"; qoldiq "остатки", "leftovers"; tekşiriş "проверить", "scan"; tozalaş "очистить", "clean up".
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

Worktreeʼlar
Worktree
Worktrees

Claude worktreeʼlari
Worktree от Claude
Claude worktrees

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
What to find?

Çangni artamiz,\nçinni qoladi
Пыль сметём,\nфарфор цел
The dust goes,\nthe china stays

Claude qoldirgan\niş nusxalari
Рабочие копии\nпосле Claude
Working copies\nClaude left

Dasturlaşdan\nqolgan çiqindi
Что осталось\nот разработки
What coding\nleaves behind

Yiğilib qolgan\nkeş va jurnallar
Накопившийся\nкэш и журналы
Piled-up\ncaches and logs

Joyni yeb yotgan\nkatta fayllar
Большие файлы,\nсъевшие место
Large files\neating up space

Ikki marta\nsaqlangan fayllar
Одно и то же,\nно дважды
Files you\nkeep twice

Ilovani izi bilan\nöçiriş
Удаление\nбез остатков
Remove an app\nand its traces

Diskda nima\nqança joy oladi
Чем занят\nваш диск
What fills\nyour disk

Oddiy gap bilan yozing: nima, qança katta, qaçondan beri kerak emas.
Напишите обычными словами: что искать, какого размера, как давно не нужно.
Write it in plain words: what, how big, how long since you needed it.

Worktreeʼlar, keş, katta fayllar va ilovalarni bir yöla körib çiqadi. Siz tasdiqlamagunça heç narsa öçmaydi.
Проверит сразу worktree, кэш, большие файлы и приложения. Без вашего согласия ничего не удалится.
Looks through worktrees, caches, large files and apps in one go. Nothing is removed until you agree.

Har bir worktree içida saqlanmagan yoki yuborilmagan iş bor-yöqligi tekşiriladi. Faqat bexatarlari belgilanadi.
В каждом worktree ищет несохранённую и неотправленную работу. Отмечает только то, что удалить безопасно.
Checks every worktree for unsaved or unpushed work. Only the safe ones get ticked.

Xcode, simulyator, Docker va npm qoldiqlari. Faqat qayta yiğiladigan yoki yuklanadiganlari belgilanadi.
Остатки Xcode, симулятора, Docker и npm. Отмечает только то, что соберётся или скачается заново.
Leftovers of Xcode, simulators, Docker and npm. Only what can be rebuilt or downloaded again gets ticked.

Ilovalar özi qayta yaratadigan fayllar. Oçiq turgan ilovalarnikiga tegilmaydi.
Файлы, которые приложения создадут заново. Файлы открытых приложений не трогает.
Files that apps make again by themselves. Those of open apps are left alone.

100 MB dan katta fayllar, uzoq vaqt oçilmaganlari alohida. Qaysi biri kerakligini özingiz hal qilasiz.
Файлы больше 100 МБ, давно не открытые отдельно. Что из них нужно, решаете вы.
Files over 100 MB, with the long unopened ones apart. You decide which to keep.

Nomi har xil bölsa ham, içi aynan bir xil fayllar topiladi. Bittasi har doim joyida qoladi.
Находит файлы с одинаковым содержимым, даже если имена разные. Один всегда остаётся на месте.
Finds files with the same contents even under different names. One copy always stays.

Ilova bilan birga uning keş, sozlama va boşqa qoldiqlarini ham topadi.
Вместе с приложением находит его кэш, настройки и другие остатки.
Finds the caches, settings and other leftovers that belong to an app.

Bu Macʼda git örnatilmagan, şuning uçun worktreeʼlar tekşirilmadi.
На этом Mac не установлен git, поэтому worktree не проверялись.
Git is not installed on this Mac, so worktrees were not checked.

%@ tasini Savatdan öçirib bölmadi. Savatni Finderʼda böşating yoki Çinniga töliq disk ruxsatini bering.
Не удалось удалить из Корзины: %1. Очистите Корзину в Finder или дайте Çinni полный доступ к диску.
Could not erase %1 {1:item|items} from the Trash. Empty the Trash in Finder or give Çinni full disk access.

Worktreeʼlar yiğilsa, ogohlantirsin
Предупреждать, если накопятся worktree
Warn Me When Worktrees Pile Up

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
%1 {1:месяц|месяца|месяцев} назад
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

Bu yer allaqaçon toza
Здесь уже чисто
Already clean here

Tekşirib bölmadi
Не удалось проверить
Could not scan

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

Hammasi qayta yaratiladi yoki serverda saqlangan.
Всё это создастся заново или уже есть на сервере.
All of it can be made again or is saved on the server.

%@ tasini özingiz tanladingiz. Ularni yana bir körib çiqing.
Вы сами отметили %1 {1:объект|объекта|объектов}. Просмотрите ещё раз.
You ticked %1 {1:item|items} yourself. Please look once more.

Diqqat
Внимание
Attention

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

Tanlovni oliş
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

kamida şunça joy bexatar böşaydi
как минимум столько можно безопасно освободить
at least this much can be freed safely

%@ ta topildi, %@ bexatar tozalanadi
Найдено: %1, безопасно очистить %2
%1 found, %2 safe to clean up

%@ ta papka, %@ tasi tanlandi
%1 {1:папка|папки|папок}, выбрано: %2
%1 {1:folder|folders}, %2 selected

%@ ta fayl, özingiz tanlaysiz
%1 {1:файл|файла|файлов}, выбираете вы
%1 {1:file|files}, you choose

%@ ta ilova, özingiz tanlaysiz
%1 {1:приложение|приложения|приложений}, выбираете вы
%1 {1:app|apps}, you choose

%@ böş
Свободно %1
%1 free

Disk hajmi %@
Объём диска %1
Disk size %1

Töliq disk ruxsati yöq
Нет полного доступа
No full disk access

Berilsa, macOS har papka uçun alohida söramaydi. Sozlamani oçiş
С ним macOS не спросит о каждой папке. Открыть настройки
With it macOS stops asking per folder. Open settings

Til
Язык
Language

Tozalab qayta yoziş
Очистить и написать заново
Clear and write again

1 GB dan katta eski videolar
старые видео больше 1 ГБ
old videos over 1 GB

bir oydan beri oçilmagan worktreeʼlar
worktree, не открытые месяц
worktrees not opened for a month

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
Nothing like that

Fayllar faqat nomi, turi, hajmi va vaqti böyiça qidiriladi, içidagi matn qaralmaydi.
Файлы ищутся по имени, типу, размеру и времени, но не по тексту внутри.
Files are searched by name, kind, size and time, not by the text inside them.

nimani öçirsam böladi
что можно удалить
what can I delete

Bunday nom yöq, usiz qidirildi
Такого имени нет, поиск идёт без него
No such name, searched without it

%@ şarti bölmasa, %@ ta topiladi
Без условия «%1» найдётся %2
Without “%1” there would be %2

Şartni oliş
Убрать условие
Drop it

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
Файлы переезжают в Корзину
Files are moving to the Trash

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

Joyni hozir böşatiş
Освободить сейчас
Free the space now

Savatda qoldiriş
Оставить в Корзине
Keep in the Trash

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

Bu versiya kerak emas
Пропустить версию
Skip this version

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

Worktreeʼlar %@ joy egallab turibdi
Worktree занимают %1
Worktrees take up %1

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

Yiğilib ketsa, ogohlantirsin
Предупреждать, если накопятся
Warn me when they pile up

Sozlamani oçiş
Открыть настройки
Open settings

macOS sozlamalarida Çinni xabarlariga ruxsat berilmagan.
В настройках macOS уведомления от Çinni запрещены.
Notifications from Çinni are off in macOS settings.

macOS sozlamalarida Çinniga fonda işlaş taqiqlangan.
В настройках macOS для Çinni запрещена работа в фоне.
Çinni may not run in the background, says macOS settings.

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

Ilovalar keşi
Кэш приложений
App caches

Jurnallar
Журналы
Logs

Dasturlaş vositalari
Инструменты разработки
Developer tools

Kerak bölsa qayta yuklanadi yoki yiğiladi
При необходимости скачается или соберётся заново
Downloaded or rebuilt when needed

Ilova uni özi qayta yaratadi
Приложение создаст заново
The app makes it again

Eski iş yozuvlari
Старые записи о работе
Old activity records

Xcode qayta yiğadi
Xcode соберёт заново
Xcode builds it again

Içida katta modellar bölişi mumkin, körib tanlang
Внутри могут быть большие модели, посмотрите сами
May hold large models, look before choosing

Dastur hozir oçiq, avval yoping
Программа открыта, сначала закройте
The program is open, close it first

Ilova hozir oçiq, avval yoping
Приложение открыто, сначала закройте
The app is open, close it first

Qayta yuklaş uzoq çözilişi mumkin
Скачивать заново может быть долго
Downloading again may take long

Yarim yildan beri oçilmagan
Не открывали полгода
Not opened for half a year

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

Bu worktree emas
Это не worktree
Not a worktree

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

Worktree
Worktree
Worktree

Keş
Кэш
Cache

Jurnal
Журнал
Log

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

Qayta yiğiladi, worktree joyida qoladi
Соберётся заново, worktree останется
Rebuilt when needed, the worktree stays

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
Каждая папка — кусочек блюда: чем он больше, тем больше места занято. Нажмите, чтобы войти внутрь. Ничего не удаляется.
Each folder is a piece of the plate: the bigger it is, the more space it takes. Click to go inside. Nothing is deleted.

%@ ta, şundan %@ tasi Savatsiz öçadi
{1:объект|объекта|объектов}: %1, минуя Корзину: %2
{1:item|items}: %1, skipping the Trash: %2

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
Общие копии
Shared copies

Böş joy
Свободно
Free space

%@ ta mayda narsa
мелочи: %1
small items: %1

%@ ta fayl
файлы: %1
files: %1

band, jami %@
занято из %1
used of %1

oq çinni, hali böş
белый фарфор, ещё свободно
white china, still free

Oçiş uçun bosing
Нажмите, чтобы открыть
Click to open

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

Bu yerni “%@” bölimida xavfsiz tozalaş mumkin
Это место можно безопасно очистить в разделе «%1»
This can be cleaned safely in “%1”

Hozir işlatilmoqda, işi tugagaç urinib köring
Сейчас используется, попробуйте позже
In use right now, try again when it is done

Uning öz dasturi öçira olmadi
Его собственная программа не смогла удалить
Its own program could not delete it

Paketlar keşi
Кэш пакетов
Package caches

Oçilmaydigan simulyatorlar
Нерабочие симуляторы
Simulators that cannot open

Boşqa keş va modellar
Другой кэш и модели
Other caches and models

Kerak bölsa, özi qayta yuklaydi
При необходимости загрузит заново
Downloads again by itself when needed

Yuklab olingan modellar, qayta yuklaş uzoq çöziladi
Загруженные модели, повторная загрузка долгая
Downloaded models, slow to download again

Sinov brauzerlari, keyin qölda qayta yuklanadi
Браузеры для тестов, потом загружаются вручную
Test browsers, downloaded again by hand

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
%1 makes it again

Yiğiş natijasi, Xcode qayta yiğadi
Результат сборки, Xcode соберёт заново
Build output, Xcode builds it again

Xcode qayta yaratadi
Xcode создаст заново
Xcode makes it again

Xcode qayta yuklaydi
Xcode загрузит заново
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
Made again when a simulator opens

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
Отсюда может работать запущенный инструмент
A running tool may have been opened from here

Yarn (yangi)
Yarn (новый)
Yarn (new)

Loyihalar kutubxonani şu yerdan oçadi
Проекты берут библиотеки отсюда
Projects open their libraries from here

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
На этой системе работают эмуляторы, загружается заново
Emulators run on this system, can be downloaded again

Tizim fayli
Образ системы
System image

Ollama modellari
Модели Ollama
Ollama models

Nima ekanini bilsangiz, tanlang
Выбирайте, если знаете, что это
Select it if you know what it is

uvx vositalari şu yerdan oçilgan bölişi mumkin
Отсюда могут работать инструменты uvx
uvx tools may be running from here

Hozir işlatilmoqda, işi tugagaç tozalang
Сейчас используется, очистите позже
In use right now, clean it when it is done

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
Удаляется минуя Корзину. %1
Skips the Trash. %1

%@ tizimi
Система %1
%1 system

Kerak bölsa, Xcodeʼdan qayta yuklanadi
При необходимости загружается снова из Xcode
Can be downloaded again from Xcode

Yiğiş keşi
Кэш сборки
Build cache

Keyingi yiğişda qayta yaratiladi
Создастся заново при следующей сборке
Made again on the next build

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
"""#
}
