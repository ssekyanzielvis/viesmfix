// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get appName => 'ViesMFix';

  @override
  String get home => 'الرئيسية';

  @override
  String get search => 'بحث';

  @override
  String get watchlist => 'قائمتي';

  @override
  String get profile => 'الملف الشخصي';

  @override
  String get settings => 'الإعدادات';

  @override
  String get language => 'اللغة';

  @override
  String get theme => 'المظهر';

  @override
  String get darkMode => 'الوضع الداكن';

  @override
  String get lightMode => 'الوضع الفاتح';

  @override
  String get systemDefault => 'افتراضي النظام';

  @override
  String get trending => 'الشائع';

  @override
  String get popular => 'الأكثر شعبية';

  @override
  String get topRated => 'الأعلى تقييماً';

  @override
  String get upcomingMovies => 'قريباً';

  @override
  String get nowPlaying => 'يُعرض الآن';

  @override
  String get searchMovies => 'ابحث عن الأفلام...';

  @override
  String get noResults => 'لم يتم العثور على نتائج';

  @override
  String get tryDifferentSearch => 'جرب كلمة بحث مختلفة';

  @override
  String get addToWatchlist => 'أضف إلى قائمتي';

  @override
  String get removeFromWatchlist => 'إزالة من قائمتي';

  @override
  String get rateMovie => 'قيم الفيلم';

  @override
  String get writeReview => 'اكتب مراجعة';

  @override
  String get share => 'مشاركة';

  @override
  String get watchTrailer => 'شاهد الإعلان';

  @override
  String get moodMatcher => 'كاشف المزاج';

  @override
  String get howAreYouFeeling => 'كيف تشعر؟';

  @override
  String get watchParties => 'حفلات المشاهدة';

  @override
  String get createParty => 'إنشاء حفلة';

  @override
  String get joinParty => 'انضم إلى حفلة';

  @override
  String get trivia => 'معلومات عامة';

  @override
  String get startQuiz => 'ابدأ الاختبار';

  @override
  String get yourScore => 'نقاطك';

  @override
  String get achievements => 'الإنجازات';

  @override
  String get level => 'المستوى';

  @override
  String get streak => 'السلسلة';

  @override
  String daysStreak(int count) {
    return '$count أيام';
  }

  @override
  String get movieDNA => 'الحمض النووي للأفلام';

  @override
  String get yourTasteProfile => 'ملف تعريف ذوقك';

  @override
  String get journal => 'اليوميات';

  @override
  String get addEntry => 'أضف إدخالاً';

  @override
  String get signIn => 'تسجيل الدخول';

  @override
  String get signUp => 'التسجيل';

  @override
  String get signOut => 'تسجيل الخروج';

  @override
  String get email => 'البريد الإلكتروني';

  @override
  String get password => 'كلمة المرور';

  @override
  String get forgotPassword => 'نسيت كلمة المرور؟';

  @override
  String get continueWithGoogle => 'متابعة مع Google';

  @override
  String get continueWithApple => 'متابعة مع Apple';

  @override
  String get genres => 'الأنواع';

  @override
  String get cast => 'الممثلون';

  @override
  String get director => 'المخرج';

  @override
  String get releaseDate => 'تاريخ الإصدار';

  @override
  String get runtime => 'المدة';

  @override
  String minutesShort(int count) {
    return '$countد';
  }

  @override
  String get rating => 'التقييم';

  @override
  String get reviews => 'المراجعات';

  @override
  String get similarMovies => 'أفلام مشابهة';

  @override
  String get recommendations => 'التوصيات';

  @override
  String get favorites => 'المفضلة';

  @override
  String get filters => 'الفلاتر';

  @override
  String get sortBy => 'ترتيب حسب';

  @override
  String get apply => 'تطبيق';

  @override
  String get cancel => 'إلغاء';

  @override
  String get save => 'حفظ';

  @override
  String get delete => 'حذف';

  @override
  String get edit => 'تعديل';

  @override
  String get loading => 'جاري التحميل...';

  @override
  String get error => 'خطأ';

  @override
  String get retry => 'إعادة المحاولة';

  @override
  String get notifications => 'الإشعارات';

  @override
  String get privacy => 'الخصوصية';

  @override
  String get about => 'حول';

  @override
  String get version => 'الإصدار';

  @override
  String get logout => 'تسجيل الخروج';

  @override
  String get confirm => 'تأكيد';

  @override
  String get close => 'إغلاق';

  @override
  String get news => 'الأخبار';

  @override
  String get newsHeadlines => 'العناوين الرئيسية';

  @override
  String get newsSearch => 'بحث الأخبار';

  @override
  String get newsBookmarks => 'المقالات المحفوظة';

  @override
  String get newsGeneral => 'عام';

  @override
  String get newsTechnology => 'التقنية';

  @override
  String get newsSports => 'الرياضة';

  @override
  String get newsBusiness => 'الأعمال';

  @override
  String get newsEntertainment => 'الترفيه';

  @override
  String get newsScience => 'العلوم';

  @override
  String get newsHealth => 'الصحة';

  @override
  String get newsNoArticles => 'لم يتم العثور على مقالات إخبارية';

  @override
  String get newsLoadFailed => 'تعذر تحميل الأخبار';

  @override
  String get newsSearchPlaceholder => 'ابحث في الأخبار...';

  @override
  String get newsNoBookmarks => 'لا توجد محفوظات بعد';

  @override
  String get newsBookmarkHint => 'احفظ المقالات لقراءتها لاحقاً';

  @override
  String get newsReadFullArticle => 'قراءة المقال كاملاً';

  @override
  String get newsShare => 'مشاركة المقال';

  @override
  String get newsRemoveBookmark => 'إزالة من المحفوظات';

  @override
  String get newsRemoveBookmarkMessage => 'إزالة هذا المقال من المحفوظات؟';

  @override
  String get newsRateLimitError => 'تم تجاوز الحد المسموح';

  @override
  String get newsConnectionError => 'خطأ في الاتصال';

  @override
  String get newsAuthError => 'خطأ في المصادقة';

  @override
  String get movies => 'الأفلام';

  @override
  String get liveSports => 'الرياضة المباشرة';

  @override
  String get downloads => 'التنزيلات';

  @override
  String get aiHub => 'مركز الذكاء الاصطناعي';

  @override
  String get noRecommendations => 'لا توجد توصيات متاحة.';

  @override
  String get feedLoadFailed => 'تعذر تحميل الخلاصة';
}
