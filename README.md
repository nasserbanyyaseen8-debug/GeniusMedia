# Genius Media 🎬

تطبيق **Genius Media** لتحميل وإدارة الوسائط على iOS — مكتوب بالكامل بـ **SwiftUI** ومعماريّة **MVVM + Combine** نظيفة، بواجهة عربية (RTL) افتراضيًا مع تبديل فوري إلى الإنجليزية (LTR)، ويعتمد على خادم استخراج (FastAPI + yt-dlp + FFmpeg) لروابط YouTube و Instagram و TikTok و X والملفات المباشرة.

> **الحد الأدنى لنظام التشغيل:** iOS 14.0 (يستخدم فقط واجهات iOS 14 — لا يوجد `AsyncImage` ولا `NavigationStack` ولا `foregroundStyle` ولا أي واجهة أحدث).
> **المطوّرون:** [@ffipa](https://t.me/ffipaa) (الأساسي) و [@qqd_3](https://t.me/qqd_3) (المساعد).

---

## المحتويات

- [المزايا](#المزايا)
- [بنية المشروع](#بنية-المشروع)
- [تشغيل التطبيق على Xcode](#تشغيل-التطبيق-على-xcode)
- [خادم الاستخراج](#خادم-الاستخراج)
- [البناء عبر GitHub Actions (IPA)](#البناء-عبر-github-actions-ipa)
- [التوقيع و App Group على جهاز حقيقي](#التوقيع-و-app-group-على-جهاز-حقيقي)
- [أوامر البناء المطلوبة](#أوامر-البناء-المطلوبة)
- [ملاحظات وحقوق النشر](#ملاحظات-وحقوق-النشر)

---

## المزايا

### شاشة الترحيب (Welcome)
- شعار Genius Media وهوية بصرية كاملة (تدرّج بنفسجي/سماوي).
- عبارة **«اذكر الله»** بشكل بارز.
- بطاقات تفاعلية للمطوّرين: [@ffipa](https://t.me/ffipaa) و [@qqd_3](https://t.me/qqd_3) تُفتح في تطبيق Telegram.
- تبديل فوري للغة (عربي/إنجليزي).
- مفتاح **«لا تظهر هالقائمة مرة ثانية»** محفوظ عبر `@AppStorage("hideWelcomeScreen")`.
- زر دخول واضح، وإمكانية إعادة عرض الشاشة لاحقًا من الإعدادات.

### الرئيسية (Home)
- لصق ذكي للرابط من الحافظة + فحص تلقائي للرابط.
- فحص الروابط الاجتماعية عبر **Extractor API**، والروابط المباشرة (`.mp4` / `.m4a` …) دون خادم.
- استخراج العنوان، المدة، الصورة المصغّرة، الرافع، والحجم التقديري.
- 4 جودات: **4K / 1080p / 720p / 480p** × 4 صيغ: **MP4 / MKV / M4A / MP3**.
- وضعان: **فيديو + صوت** أو **صوت فقط**.
- رسائل واضحة للمحتوى المحمي/الخاص/المقيّد بالعمر/المحجوب جغرافيًا بدل أخطاء غامضة.
- اختيار الجودة والوضع والصيغة مع تعطيل غير المتاح.

### التحميلات (Downloads)
- تحميل بالخلفية عبر `URLSession` (background configuration).
- إيقاف مؤقت / استئناف / إلغاء / إعادة المحاولة.
- سرعة التحميل والوقت المتوقع (`ETA`) وشريط التقدم.
- استئناف بعد إعادة تشغيل التطبيق (persistence في `Application Support`).
- معالجة محلية عند الإمكان: تصدير MP4 و استخراج صوت M4A عبر AVFoundation للملفات المباشرة المدعومة.

### الملفات (Files)
- مكتبة داخل `Documents/GeniusMedia` (تظهر أيضًا في تطبيق الملفات).
- مجلدات، نقل، إعادة تسمية، حذف آمن مع تأكيد.
- بحث فوري، فرز (الاسم/التاريخ/الحجم/النوع)، تصنيفات (فيديو، صوت، صور، ملفات).
- معاينة وتشغيل داخلي (فيديو عبر `AVPlayerViewController`، صور، صوت، PDF/نصوص…).
- مشاركة عبر Share Sheet أصلي، حفظ في الصور، وحفظ في تطبيق الملفات.
- استيراد ما يتم مشاركته من تطبيقات أخرى عبر **Share Extension** مدمج.

### الإعدادات (Settings)
- المظهر: داكن / فاتح / تلقائي (مع الهوية اللونية المحددة: داكن `#090814→#14102E` وبطاقات `#1E193B`، فاتح `#F7F6FF→#EEF2FF` وبطاقات بيضاء).
- اللغة: العربية / English.
- خادم الاستخراج: Base URL + مفتاح API اختياري + **حفظ** + **اختبار الاتصال**.
- الجودة الافتراضية، التحميل عبر Wi-Fi فقط، اللصق التلقائي، الحفظ التلقائي في الصور.
- إحصائيات التخزين وتنظيف الكاش (مع تأكيد).
- إعادة عرض شاشة الترحيب.
- نبذة عن التطبيق والمطوّرين والإصدار.

### Share Extension
- يستقبل الروابط، النصوص، الصور، الفيديو والملفات من قائمة المشاركة في iOS.
- يخزّنها في حاوية App Group (`Inbox/pending.json` + `Inbox/Attachments/…`) ثم يفتح التطبيق (أو يضغط المستخدم «افتح Genius Media») ليكمل الاستيراد تلقائيًا.

---

## بنية المشروع

```
GeniusMedia/
├── GeniusMedia/                      # تطبيق iOS (SwiftUI + MVVM + Combine)
│   ├── App/                          # نقطة الدخول، الحاوية، الراوتر، الإعدادات
│   ├── Core/
│   │   ├── DesignSystem/             # الثيم، البطاقات، الزجاج/blur الحقيقي، الهبْتكس
│   │   ├── Extensions/               # مساعدات صغيرة
│   │   ├── Localization/             # ar-SA / en-US ونصوص L10n
│   │   └── Storage/                  # مسارات التخزين وإدارة الكاش
│   ├── Features/
│   │   ├── Welcome/                  # شاشة الترحيب (ملف مستقل WelcomeView.swift)
│   │   ├── Home/                     # الرئيسية + HomeViewModel
│   │   ├── Downloads/                # التحميلات
│   │   ├── Files/                    # مدير الملفات والمعاينة
│   │   ├── Root/                     # الشريط السفلي العائم (blur حقيقي)
│   │   └── Settings/                 # الإعدادات
│   ├── Models/                       # نماذج التحميل، الاستخراج، الملفات
│   ├── Services/
│   │   ├── Download/                 # DownloadManager, ExtractorService, LinkInspector, MediaProcessor, NetworkMonitor
│   │   └── Files/                    # FileRepository/Store, PhotoSaver, SharedInboxService
│   └── Resources/                    # Info.plist, Entitlements, PrivacyInfo, Assets.xcassets
├── GeniusMediaShareExtension/        # إضافة المشاركة (UIKit) + Info.plist + Entitlements
├── scripts/generate_app_icon.py      # توليد أيقونة 1024×1024 + كتالوج الأصول
├── GeniusMedia.xcodeproj/            # مشروع Xcode (مولّد، objectVersion 56)
└── .github/workflows/ios-ipa.yml     # بناء IPA غير موقّع + رفعه كـ Artifact/Release
```

---

## تشغيل التطبيق على Xcode

1. افتح `GeniusMedia.xcodeproj` على macOS مع **Xcode 15 أو أحدث**.
2. اختر فريق التوقيع (Signing & Capabilities → Team) لكل من الهدفين `GeniusMedia` و `GeniusMediaShareExtension`.
3. غيّر معرّفات الحزم إذا لزم الأمر (`com.geniusmedia.app` و `com.geniusmedia.app.share`) وأضف مجموعة App Group `group.com.geniusmedia.app` للحسابين.
4. شغّل على جهاز أو محاكي iOS 14+.

> التطبيق يستهدف iOS 14.0 وما فوق. إذا أردت اختباره على المحاكي فقط، لا تحتاج إلى فريق توقيع.

---

## خادم الاستخراج

الخادم مستودع منفصل (`media-extractor-api`) ومنشور على Railway، وعنوانه مضبوط في مفتاح `EXTRACTOR_BASE_URL` داخل `GeniusMedia/Resources/Info.plist`.

مفتاح API: يُدخل مرة واحدة من **الإعدادات**، أو يوضع في `EXTRACTOR_API_KEY` في نفس الملف (فقط إذا كان المستودع خاصًا).

> **ملاحظة ATS:** التطبيق يسمح حاليًا بـ HTTP (`NSAllowsArbitraryLoads = true`) حتى تعمل الروابط المباشرة غير المشفّرة.

---

## البناء عبر GitHub Actions (IPA)

يحتوي `.github/workflows/ios-ipa.yml` على وظيفة تبني التطبيق على `macos-latest` بدون توقيع، ثم تحزم `GeniusMedia.app` داخل `GeniusMedia-unsigned.ipa`:

- عند كل `push` أو `pull_request` إلى `main`: تُشغّل البناء وتُرفع الـ IPA كـ **Artifact** باسم `GeniusMedia-unsigned-ipa`.
- عند إنشاء وسم `v*` (مثل `v1.0.0`): تُرفع الـ IPA أيضًا كمرفق في **GitHub Release**.

```bash
git tag v1.0.0
git push origin v1.0.0
```

### ملاحظة مهمة حول الـ IPA غير الموقّع

ملف IPA الناتج **غير موقّع** ولا يمكن تثبيته مباشرة على جهاز عادي غير Jailbroken. لتثبيته:

- أعد توقيعه بحسابك باستخدام **Sideloadly / AltStore / Xcode** (يتطلب Apple ID مجاني أو حساب مطوّر)، أو
- استخدمه مع أدوات التثبيت الموقّعة (TrollStore على الإصدارات المدعومة)، أو
- افتح المشروع في Xcode ووقّعه بفريقك ثم `Product → Archive`.

---

## البناء عبر CircleCI (بديل مُتحقَّق منه)

يحتوي `.circleci/config.yml` على نفس البناء على macOS باستخدام صورة **Xcode 15.4** (آخر إصدار يدعم هدف iOS 14.0؛ Xcode 26/27 يرفضان أقل من iOS 15 كخطأ بناء):

- وظيفة `build-unsigned`: تبني التطبيق وامتداد المشاركة بدون توقيع، ثم تحزم `GeniusMedia-unsigned.ipa` وتنشرها كـ Artifact.

شارة الحالة:

[![CircleCI](https://circleci.com/gh/nasserbanyyaseen8-debug/GeniusMedia.svg?style=svg)](https://circleci.com/gh/nasserbanyyaseen8-debug/GeniusMedia)

لتنزيل الـ IPA: افتح آخر Pipeline ناجح على [CircleCI](https://circleci.com/gh/nasserbanyyaseen8-debug/GeniusMedia) → وظيفة `build-unsigned` → تبويب **Artifacts** → نزّل الملف `ipa` (أعد تسميته إلى `GeniusMedia-unsigned.ipa`).

> في 30 ديسمبر 2026 تعطّل مزوّد GitHub-hosted runners عالميًا وبقيت وظائف GitHub Actions عالقة في `queued`؛ لذلك تم التحقق من البناء الفعلي ونشر أول IPA بنجاح عبر CircleCI.

---

## التوقيع و App Group على جهاز حقيقي

- الهدفان يستخدمان `CODE_SIGN_STYLE = Automatic` و `DEVELOPMENT_TEAM = ""` — أضف فريقك من Xcode.
- **Share Extension** يحتاج نفس مجموعة App Group `group.com.geniusmedia.app` في Entitlements الخاص بالهدفين، وإلا يعمل التطبيق لكن المشاركة لن تنتقل عبر الحاوية (يوجد مسار بديل محلي لكنه لا يعبر بين العمليات).
- إن غيّرت معرّفات الحزم، عدّل:
  - `PRODUCT_BUNDLE_IDENTIFIER` في `project.pbxproj` للهدفين،
  - `AppConfig.appGroupIdentifier` في `AppLanguage.swift`،
  - `appGroupID` في `ShareViewController.swift`،
  - `Info.plist` (`CFBundleURLName`) ومخطط `geniusmedia://`.

---

## أوامر البناء المطلوبة

الأمر الذي طُلب تشغيله محليًا (على macOS) هو:

```bash
git fetch origin --prune && git pull --ff-only origin main && \
rm -rf ~/Library/Developer/Xcode/DerivedData/GeniusMedia-* && \
xcodebuild -project GeniusMedia.xcodeproj -scheme GeniusMedia \
  -destination 'generic/platform=iOS' -sdk iphoneos \
  IPHONEOS_DEPLOYMENT_TARGET=14.0 CODE_SIGNING_ALLOWED=NO clean build
```

نفس الأمر تقريبًا يُنفَّذ تلقائيًا في GitHub Actions مع `-configuration Release` و `-derivedDataPath build/DerivedData` وحزم الناتج كـ IPA.

---

## ملاحظات وحقوق النشر

- حمّل فقط المحتوى الذي تملكه أو لديك إذن بحفظه، والتزم بشروط الخدمة لكل منصة وقوانين حقوق النشر المعمول بها.
- بعض المنصات تغيّر واجهاتها باستمرار؛ حدّث حزمة `yt-dlp` في الخادم دوريًا.
- ملفات 4K غير المشفّرة بـ H.264 قد تحتاج تحويلًا إلى H.264 لتوافق iOS، وهو عملية ثقيلة على الخوادم الصغيرة؛ يُفضّل MKV لنسخ البث بدون إعادة ترميز.
- التطبيق لا يجمع أي بيانات ولا يتصل بأي خادم ما لم تضبطه أنت.

صنع بحب 🇸🇦 — **Genius Media**
