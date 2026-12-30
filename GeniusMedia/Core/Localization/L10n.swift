import Foundation

/// Lightweight runtime localization. Switching `language` updates every screen
/// immediately without restarting the app or reloading bundles.
struct L10n {
    let language: AppLanguage

    init(language: AppLanguage) { self.language = language }

    private func t(_ ar: String, _ en: String) -> String {
        language == .arabic ? ar : en
    }

    // MARK: Common
    var appName: String { "Genius Media" }
    var cancel: String { t("إلغاء", "Cancel") }
    var save: String { t("حفظ", "Save") }
    var delete: String { t("حذف", "Delete") }
    var retry: String { t("إعادة المحاولة", "Retry") }
    var close: String { t("إغلاق", "Close") }
    var back: String { t("رجوع", "Back") }
    var done: String { t("تم", "Done") }
    var loading: String { t("جاري التحميل...", "Loading...") }
    var all: String { t("الكل", "All") }
    var ok: String { t("طيب", "OK") }
    var errorTitle: String { t("صار خطأ", "Something went wrong") }
    var refresh: String { t("تحديث", "Refresh") }
    var search: String { t("ابحث...", "Search...") }
    var unknown: String { t("غير معروف", "Unknown") }

    // MARK: Tabs
    var tabHome: String { t("الرئيسية", "Home") }
    var tabDownloads: String { t("التنزيلات", "Downloads") }
    var tabFiles: String { t("ملفاتك", "Files") }
    var tabSettings: String { t("الإعدادات", "Settings") }

    // MARK: Welcome
    var rememberAllah: String { "اذكر الله" }
    var welcomeDhikr: String { language == .arabic ? "سبحان الله وبحمده، سبحان الله العظيم" : "Glory be to Allah and praise be to Him" }
    var welcomeTagline: String { t("حمّل، رتّب، واستمتع بملفاتك — كل شيء في مكان واحد.", "Download, organize and enjoy your media — all in one place.") }
    var primaryDeveloper: String { t("المطور الرئيسي", "Lead Developer") }
    var secondaryDeveloper: String { t("المطور الثانوي", "Co-Developer") }
    var telegramHint: String { t("اضغط للتواصل عبر تيليجرام", "Tap to connect on Telegram") }
    var languageLabel: String { t("اللغة", "Language") }
    var arabicName: String { "العربية" }
    var hideWelcome: String { t("لا تظهر هالقائمة مرة ثانية", "Don't show this screen again") }
    var enterApp: String { t("دخول", "Enter") }
    var welcomeBadge: String { t("مجاني بالكامل • بدون اشتراكات", "100% free • No subscriptions") }

    // MARK: Home
    var homeTitle: String { t("الرئيسية", "Home") }
    var homeBadge: String { t("مجاني بالكامل", "100% free") }
    var homeGreeting: String { t("هلا والله 👋", "Hey there 👋") }
    var homeSubtitle: String { t("الصق رابط الميديا وجيب لك اللي تبيه.", "Paste a media link and get what you want.") }
    var pasteFromClipboard: String { t("الصق من الحافظة", "Paste from clipboard") }
    var linkPlaceholder: String { t("الصق الرابط هنا", "Paste the link here") }
    var linkFieldTitle: String { t("رابط الميديا", "Media link") }
    var checkLink: String { t("افحص الرابط", "Check link") }
    var checkingLink: String { t("نجيك نتأكد من الرابط...", "Checking your link...") }
    var linkReadyDirect: String { t("رابط مباشر وجاهز للتحميل", "Direct link, ready to download") }
    var linkReadyExtracted: String { t("لقيناه لك! اختر الجودة والصيغة", "Found it! Pick quality and format") }
    var pasteSuccess: String { t("لصقنا الرابط لك ✨", "Link pasted ✨") }
    var autoPasteSuccess: String { t("لصقنا الرابط تلقائياً ✨", "Link pasted automatically ✨") }
    var clipboardEmpty: String { t("الحافظة فاضية.", "Clipboard is empty.") }
    var clipboardNoLink: String { t("ما لقينا رابط في الحافظة.", "No link found in clipboard.") }
    var qualityTitle: String { t("وش تبي الجودة؟", "What quality do you want?") }
    var modeTitle: String { t("وش تبي تحمّل؟", "What do you want to download?") }
    var modeVideo: String { t("فيديو مع الصوت", "Video + audio") }
    var modeAudio: String { t("صوت فقط", "Audio only") }
    var formatTitle: String { t("الصيغة", "Format") }
    var audioQualityNote: String { t("للصوت نختار لك أفضل جودة متاحة.", "For audio we pick the best available quality.") }
    var startDownload: String { t("حمّل الآن", "Download now") }
    var extractingNote: String { t("السيرفر يجهّز لك الملف بالجودة والصيغة اللي اخترتها.", "The server prepares your file in the selected quality and format.") }
    var directPlanNote: String { t("رابط مباشر: ننزّله ونحوّله حسب اختيارك.", "Direct link: we download and convert it as selected.") }
    var pickLanguage: String { t("اللغة", "Language") }
    var serverLabel: String { t("المصدر", "Source") }
    var durationLabel: String { t("المدة", "Duration") }
    var directSource: String { t("رابط مباشر", "Direct link") }
    var extractorSource: String { t("سيرفر الاستخراج", "Extractor server") }
    var compatibilityMp4: String { t("بنحوّله MP4 بالجودة اللي اخترتها إذا احتاج تحويل.", "We'll convert it to MP4 at your chosen quality when needed.") }
    var compatibilityM4a: String { t("بنستخرج الصوت M4A بجودة عالية.", "We'll extract the audio as high-quality M4A.") }
    var compatibilityPassthrough: String { t("ينزل كما هو بنفس الصيغة.", "It downloads as-is in the same format.") }
    var compatibilityUnsupported: String { t("هالاختيار ما ينفع مع هالرابط المباشر. جرّب MP4 أو M4A، أو الصق رابط MKV/MP3 مباشر.", "This option isn't possible for this direct link. Try MP4 or M4A, or paste a direct MKV/MP3 link.") }
    var optionUnavailable: String { t("هالجودة مو متوفرة لهالرابط، اختر جودة ثانية.", "This quality isn't available for this link. Pick another one.") }
    var enqueuedSuccess: String { t("انضاف للتنزيلات ✅", "Added to downloads ✅") }

    // MARK: Link errors
    var errEmptyLink: String { t("الصق رابط أول، الله يعافيك.", "Paste a link first.") }
    var errInvalidLink: String { t("الرابط ما شكله صحيح. تأكد إنه يبدأ بـ http أو https.", "That link doesn't look right. Make sure it starts with http or https.") }
    var errNotDirect: String { t("هالرابط مو ملف وسائط مباشر.", "This link isn't a direct media file.") }
    var errNoServer: String { t("عشان ننزّل من يوتيوب و انستقرام وتيك توك و X، فعّل رابط سيرفر الاستخراج من الإعدادات. الروابط المباشرة تشتغل بدون سيرفر.", "To download from YouTube, Instagram, TikTok and X, set the Extractor server URL in Settings. Direct media links work without a server.") }
    var errServerUnreachable: String { t("ما قدرنا نوصل لسيرفر الاستخراج. تأكد من الرابط والإنترنت، أو الصق رابط ملف مباشر.", "Couldn't reach the Extractor server. Check the URL and connection, or paste a direct media link.") }
    var errServerRejected: String { t("سيرفر الاستخراج رفض الطلب. تأكد من إعدادات السيرفر.", "The Extractor server rejected the request. Check server settings.") }
    var errUnauthorized: String { t("مفتاح API ناقص أو غلط. أدخله من الإعدادات.", "The API key is missing or wrong. Enter it in Settings.") }
    var errPrivateContent: String { t("هالمحتوى خاص أو يحتاج تسجيل دخول، وما نقدر نوصله بدون صلاحيات. جرّب رابط عام.", "This content is private or requires login. We can't access it without credentials — try a public link.") }
    var errProtectedContent: String { t("هالمحتوى محمي (عمر مقيّد أو تحقق)، وما نتجاوز الحماية. جرّب محتوى عام متاح.", "This content is protected (age-restricted or login-gated). We don't bypass protections — try public content.") }
    var errGeoBlocked: String { t("هالمحتوى محجوب في منطقة السيرفر.", "This content is geo-blocked in the server's region.") }
    var errContentUnavailable: String { t("المحتوى مو متوفر أو انحذف من المنصة.", "This content is unavailable or was removed from the platform.") }
    var errUnsupportedSite: String { t("المنصة أو الرابط مو مدعوم.", "This platform or link isn't supported.") }
    var errHTTPStatus: String { t("الرابط ما رضى يرد", "The server returned an error") }
    var errNetwork: String { t("تعذر الاتصال. تأكد من الإنترنت وجرب مرة ثانية.", "Connection failed. Check your internet and try again.") }
    func errExtractorDetail(_ detail: String) -> String { t("رد السيرفر: \(detail)", "Server said: \(detail)") }

    // MARK: Downloads
    var downloadsTitle: String { t("التنزيلات", "Downloads") }
    var downloadsSubtitle: String { t("تابع تحميلاتك أول بأول.", "Follow your downloads in real time.") }
    var filterAll: String { t("الكل", "All") }
    var filterActive: String { t("شغّالة", "Active") }
    var filterDone: String { t("مكتملة", "Done") }
    var filterFailed: String { t("تعثرت", "Failed") }
    var emptyDownloadsTitle: String { t("ما فيه تحميلات للحين", "No downloads yet") }
    var emptyDownloadsMessage: String { t("روح للرئيسية والصق أول رابط لك.", "Head to Home and paste your first link.") }
    var emptyDownloadsFiltered: String { t("ما فيه شيء في هالتصنيف.", "Nothing in this filter.") }
    var goHome: String { t("الرئيسية", "Go to Home") }
    var stateQueued: String { t("في الطابور", "Queued") }
    var stateDownloading: String { t("جاري التحميل", "Downloading") }
    var statePaused: String { t("موقوف مؤقتاً", "Paused") }
    var stateWaitingWiFi: String { t("بانتظار الواي فاي", "Waiting for Wi-Fi") }
    var stateProcessing: String { t("نرتب الملف...", "Processing...") }
    var stateCompleted: String { t("اكتمل", "Completed") }
    var stateFailed: String { t("تعذر التحميل", "Failed") }
    var stateCancelled: String { t("ملغي", "Cancelled") }
    var pause: String { t("إيقاف مؤقت", "Pause") }
    var resume: String { t("استئناف", "Resume") }
    var cancelDownload: String { t("إلغاء", "Cancel") }
    var removeFromList: String { t("إزالة من القائمة", "Remove from list") }
    var openInFiles: String { t("افتح في ملفاتك", "Open in Files") }
    var speedLabel: String { t("السرعة", "Speed") }
    var remainingLabel: String { t("الوقت المتبقي", "Remaining") }
    var calculating: String { t("نحسبها...", "Calculating...") }
    var wifiOnlyPausedNote: String { t("التحميل متوقف لأنك مفعّل الواي فاي فقط.", "Paused because Wi-Fi only is enabled.") }
    func progressOf(_ received: String, _ total: String) -> String { language == .arabic ? "\(received) من \(total)" : "\(received) of \(total)" }
    var savedInFiles: String { t("جاهز في ملفاتك", "Ready in your Files") }
    var autoSavedPhotos: String { t("وانحفظ في الصور ✅", "Saved to Photos ✅") }
    var retryNote: String { t("بنعيد المحاولة من البداية.", "Retrying from scratch.") }
    var clearCompleted: String { t("إزالة المكتملة من القائمة", "Clear completed") }
    var errorCancelled: String { t("تم إلغاء التحميل.", "Download cancelled.") }
    var errorFile: String { t("ما قدرنا نحفظ الملف في مكتبتك.", "Couldn't save the file to your library.") }
    var errorProcessing: String { t("تعذر تجهيز الملف بعد التحميل. جرّب صيغة ثانية.", "Couldn't process the file after download. Try another format.") }
    var errorServerDownload: String { t("سيرفر الاستخراج ما قدر يجهّز الملف. جرّب جودة أو صيغة ثانية، أو تأكد إن السيرفر شغال.", "The Extractor server couldn't prepare the file. Try another quality/format or check the server.") }

    // MARK: Files
    var filesTitle: String { t("ملفاتك", "Files") }
    var filesSubtitle: String { t("كل تحميلاتك وملفاتك مرتبة هنا.", "All your downloads and files, organized.") }
    var searchFilesPlaceholder: String { t("ابحث في ملفاتك...", "Search your files...") }
    var newFolder: String { t("مجلد جديد", "New folder") }
    var folderName: String { t("اسم المجلد", "Folder name") }
    var folderNamePlaceholder: String { t("مثلاً: مقاطع سفر", "e.g. Travel clips") }
    var create: String { t("إنشاء", "Create") }
    var renameTitle: String { t("إعادة تسمية", "Rename") }
    var renamePlaceholder: String { t("الاسم الجديد", "New name") }
    var moveTitle: String { t("نقل إلى", "Move to") }
    var moveHere: String { t("نقل هنا", "Move here") }
    var rootDestination: String { t("ملفاتي (الرئيسي)", "My Files (root)") }
    var alreadyInThisFolder: String { t("الملف موجود في هذا المجلد أصلاً.", "The item is already in this folder.") }
    var rootFolderName: String { t("ملفاتي", "My Files") }
    var filterVideos: String { t("فيديو", "Videos") }
    var filterAudio: String { t("صوت", "Audio") }
    var filterImages: String { t("صور", "Images") }
    var filterArchives: String { t("أرشيف", "Archives") }
    var sortTitle: String { t("ترتيب حسب", "Sort by") }
    var sortName: String { t("الاسم", "Name") }
    var sortDate: String { t("التاريخ", "Date") }
    var sortSize: String { t("الحجم", "Size") }
    var sortType: String { t("النوع", "Type") }
    var sortAscending: String { t("تصاعدي", "Ascending") }
    var sortDescending: String { t("تنازلي", "Descending") }
    var filesEmptyTitle: String { t("ملفاتك فاضية", "Your library is empty") }
    var filesEmptyMessage: String { t("حمّل أول ملف أو أنشئ مجلد عشان ترتب ملفاتك.", "Download your first file or create a folder to get organized.") }
    var noSearchResultsTitle: String { t("ما لقينا شيء", "No results") }
    var noSearchResultsMessage: String { t("جرّب كلمة ثانية أو غيّر التصنيف.", "Try another keyword or category.") }
    var emptyFolderTitle: String { t("هالمجلد فاضي", "This folder is empty") }
    var emptyFolderMessage: String { t("انشئ مجلد جديد أو انقل ملفاتك هنا.", "Create a subfolder or move files here.") }
    var loadingFiles: String { t("نجهز ملفاتك...", "Loading your files...") }
    var openFile: String { t("فتح", "Open") }
    var share: String { t("مشاركة", "Share") }
    var saveToPhotos: String { t("حفظ في الجوال", "Save to Photos") }
    var saveToFiles: String { t("حفظ في تطبيق الملفات", "Save to Files") }
    var moveAction: String { t("نقل", "Move") }
    var deleteConfirmTitle: String { t("متأكد تبي تحذف؟", "Delete this?") }
    func deleteConfirmMessage(_ name: String, isFolder: Bool) -> String {
        isFolder
            ? t("بنحذف المجلد «\(name)» وكل اللي بداخله، وما نقدر نرجعه.", "“\(name)” and everything inside it will be permanently deleted.")
            : t("بنحذف «\(name)» نهائياً، وما نقدر نرجعه.", "“\(name)” will be permanently deleted.")
    }
    var deleteAction: String { t("احذف", "Delete") }
    var savedToPhotos: String { t("انحفظ في الصور ✅", "Saved to Photos ✅") }
    var saveToPhotosUnsupported: String { t("الصور تقبل الصور وفيديو MP4 أو MOV فقط.", "Photos accepts images and MP4 or MOV videos only.") }
    var photoAccessDenied: String { t("ما عندنا إذن نضيف للصور. فعّله من إعدادات الجوال.", "Photos permission is off. Enable it in iOS Settings.") }
    var savePhotoFailed: String { t("ما قدرنا نحفظه في الصور.", "Couldn't save to Photos.") }
    var movedSuccess: String { t("انتقل ✅", "Moved ✅") }
    var deletedSuccess: String { t("انحذف", "Deleted") }
    var renamedSuccess: String { t("تغير الاسم ✅", "Renamed ✅") }
    var folderCreated: String { t("انشأ المجلد ✅", "Folder created ✅") }
    var invalidName: String { t("الاسم فيه رموز ما تنفع أو طويل زيادة.", "That name has unsupported characters or is too long.") }
    var nameTaken: String { t("فيه عنصر بنفس الاسم، جرّب اسم ثاني.", "An item with that name already exists.") }
    var itemNotFound: String { t("ما لقينا العنصر، يمكن انحذف.", "Item not found; it may have been deleted.") }
    var cannotMoveIntoSelf: String { t("ما تقدر تنقل المجلد داخل نفسه.", "You can't move a folder into itself.") }
    var folderEmptyLabel: String { t("مجلد فاضي", "Empty folder") }
    var folderLabel: String { t("مجلد", "Folder") }
    var filterTitle: String { t("التصنيفات", "Categories") }
    var viewFile: String { t("عرض", "View") }
    func itemsCount(_ count: Int) -> String { language == .arabic ? "\(count) عنصر" : "\(count) items" }
    var parentFolderLabel: String { t("المجلد", "Folder") }
    var locationLabel: String { t("المكان", "Location") }
    var fileInfoTitle: String { t("معلومات الملف", "File info") }
    var previewTitle: String { t("معاينة", "Preview") }
    var previewUnsupported: String { t("هالملف ما يدعم المعاينة الداخلية، بس تقدر تشاركه أو تحفظه.", "This file can't be previewed here, but you can share or save it.") }
    var kindVideo: String { t("فيديو", "Video") }
    var kindAudio: String { t("صوت", "Audio") }
    var kindImage: String { t("صورة", "Image") }
    var kindArchive: String { t("أرشيف", "Archive") }
    var kindDocument: String { t("مستند", "Document") }
    var kindFolder: String { t("مجلد", "Folder") }
    var kindOther: String { t("ملف", "File") }
    var sharedImportsFolder: String { t("المشاركات", "Shared") }

    // MARK: Settings
    var settingsTitle: String { t("الإعدادات", "Settings") }
    var settingsSubtitle: String { t("خصص التطبيق على ذوقك.", "Make the app yours.") }
    var appearanceSection: String { t("المظهر", "Appearance") }
    var themeLabel: String { t("الوضع", "Theme") }
    var themeDark: String { t("داكن", "Dark") }
    var themeLight: String { t("فاتح", "Light") }
    var themeAuto: String { t("تلقائي", "Automatic") }
    var languageSection: String { t("اللغة", "Language") }
    var appLanguageLabel: String { t("لغة التطبيق", "App language") }
    var extractorSection: String { t("سيرفر الاستخراج", "Extractor server") }
    var extractorURLTitle: String { t("رابط السيرفر (Base URL)", "Server URL (Base URL)") }
    var extractorURLPlaceholder: String { t("https://your-server.com", "https://your-server.com") }
    var extractorURLNote: String { t("يوتيوب، انستقرام، تيك توك و X يحتاجون سيرفر استخراج. الروابط المباشرة تشتغل بدونه.", "YouTube, Instagram, TikTok and X need an extractor server. Direct links work without it.") }
    var extractorAPIKeyTitle: String { t("مفتاح API (اختياري)", "API key (optional)") }
    var saveServerURL: String { t("حفظ الرابط", "Save URL") }
    var testConnection: String { t("اختبار الاتصال", "Test connection") }
    var testingConnection: String { t("جاري الاختبار...", "Testing...") }
    var serverURLSaved: String { t("انحفظ رابط السيرفر ✅", "Server URL saved ✅") }
    var serverURLInvalid: String { t("رابط السيرفر لازم يبدأ بـ http:// أو https://", "Server URL must start with http:// or https://") }
    var serverConnected: String { t("متصل بالسيرفر ✅", "Server connected ✅") }
    var serverNotConfigured: String { t("حدد رابط السيرفر أول.", "Set the server URL first.") }
    func serverFailed(_ reason: String) -> String { t("فشل الاتصال: \(reason)", "Connection failed: \(reason)") }
    var downloadsSection: String { t("التحميل", "Downloads") }
    var defaultQualityLabel: String { t("الجودة الافتراضية", "Default quality") }
    var wifiOnlyLabel: String { t("التحميل عبر الواي فاي فقط", "Wi-Fi only downloads") }
    var wifiOnlySubtitle: String { t("ما نحمّل على بيانات الجوال.", "Don't download over cellular data.") }
    var autoPasteLabel: String { t("اللصق التلقائي من الحافظة", "Auto-paste from clipboard") }
    var autoPasteSubtitle: String { t("نلصق الرابط لك أول ما تفتح الرئيسية.", "Paste a link automatically when Home opens.") }
    var autoSaveLabel: String { t("الحفظ التلقائي في الصور", "Auto-save to Photos") }
    var autoSaveSubtitle: String { t("نحفظ الفيديو والصور في الصور بعد اكتمال التحميل.", "Save videos and images to Photos after download completes.") }
    var storageSection: String { t("التخزين", "Storage") }
    var storageUsedLabel: String { t("المساحة المستخدمة", "Storage used") }
    var cacheSizeLabel: String { t("الكاش والملفات المؤقتة", "Cache & temporary files") }
    var clearCache: String { t("مسح الكاش", "Clear cache") }
    var clearCacheSubtitle: String { t("تنظيف الكاش والملفات المؤقتة", "Clean cache and temporary files") }
    var clearCacheConfirmTitle: String { t("نمسح الكاش؟", "Clear cache?") }
    var clearCacheConfirmMessage: String { t("بنحذف الملفات المؤقتة والكاش فقط، وملفاتك المحملة ما بتتأثر.", "Only temporary files and cache are removed. Your downloads stay safe.") }
    var clearCacheDone: String { t("تم مسح الكاش ✅", "Cache cleared ✅") }
    func cacheFreed(_ amount: String) -> String { t("انمسح \(amount) من الملفات المؤقتة.", "Freed \(amount) of temporary files.") }
    var clearCacheNothing: String { t("الكاش فاضي أصلاً ✨", "Cache is already empty ✨") }
    var welcomeSection: String { t("نافذة الترحيب", "Welcome screen") }
    var reshowWelcomeLabel: String { t("إعادة إظهار نافذة الترحيب عند التشغيل", "Show welcome screen again") }
    var reshowWelcomeSubtitle: String { t("بنعرضها لك الحين، وكل مرة تفتح التطبيق.", "We'll show it now and on every launch.") }
    var aboutSection: String { t("عن التطبيق", "About") }
    var aboutText: String { t("منوّع وسائط خفيف وسريع، مجاني بالكامل، وبدون إعلانات.", "A lightweight, fast media downloader and file manager. 100% free, no ads.") }
    var versionLabel: String { t("الإصدار", "Version") }
    var developersLabel: String { t("المطورون", "Developers") }
    var madeWithLove: String { t("مصنوع بحب 💜", "Made with love 💜") }

    // MARK: Formatting helpers
    func speed(_ bytesPerSecond: Double) -> String {
        guard bytesPerSecond > 0 else { return "—" }
        return "\(ByteFormatter.string(bytes: Int64(bytesPerSecond), language: language))/\(language == .arabic ? "ث" : "s")"
    }

    func remaining(_ seconds: TimeInterval?) -> String {
        guard let seconds = seconds, seconds.isFinite, seconds > 0 else { return "—" }
        let total = Int(seconds.rounded())
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%d:%02d", m, s)
    }

    func duration(_ seconds: Double?) -> String {
        guard let seconds = seconds, seconds > 0 else { return "—" }
        return remaining(seconds)
    }

    func storageSummary(used: String, cache: String) -> String {
        t("المستخدم: \(used) • الكاش: \(cache)", "Used: \(used) • Cache: \(cache)")
    }
}

enum ByteFormatter {
    private static let units: [(Double, String, String)] = [
        (1_099_511_627_776, "ت.ب", "TB"),
        (1_073_741_824, "ج.ب", "GB"),
        (1_048_576, "م.ب", "MB"),
        (1_024, "ك.ب", "KB"),
        (1, "بايت", "B")
    ]

    static func string(bytes: Int64, language: AppLanguage) -> String {
        let value = Double(max(bytes, 0))
        for (index, unit) in units.enumerated() where value >= unit.0 || index == units.count - 1 {
            let converted = value / unit.0
            let formatted = index == units.count - 1 ? String(format: "%.0f", converted) : String(format: converted >= 100 ? "%.0f" : "%.1f", converted)
            return "\(formatted) \(language == .arabic ? unit.1 : unit.2)"
        }
        return "0"
    }
}

extension Date {
    func gmString(language: AppLanguage) -> String {
        let formatter = DateFormatter()
        formatter.locale = language.locale
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: self)
    }
}
