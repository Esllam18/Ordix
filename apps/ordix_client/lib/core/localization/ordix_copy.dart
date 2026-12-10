import 'package:flutter/widgets.dart';

enum Copy {
  brandHeadline('Work, in order.', 'عملك، بكل نظام.'),
  brandTagline('Order in every detail.', 'النظام في كل التفاصيل.'),
  brandDescription('One workspace for your business, built around clarity.', 'مساحة واحدة لأعمالك، مبنية على الوضوح.'),
  accessLabel('ACCOUNT ACCESS', 'الدخول إلى الحساب'),
  orUseEmail('or use your email', 'أو استخدم بريدك الإلكتروني'),
  workspaceLabel('YOUR WORKSPACE', 'مساحة عملك'),

  googleSignIn('Continue with Google', 'المتابعة باستخدام Google'),
  googleFailed('Google sign-in could not be completed. Try again.', 'تعذر تسجيل الدخول بجوجل. حاول مرة أخرى.'),
  googleUnconfigured('Google sign-in is not configured yet.', 'لم يتم إعداد تسجيل الدخول بجوجل بعد.'),
  googleConflict('This email already belongs to an account. Sign in using your existing method.', 'هذا البريد مرتبط بحساب موجود. سجل الدخول بالطريقة الحالية.'),

  signIn('Sign in', 'تسجيل الدخول'),
  signOut('Sign out', 'تسجيل الخروج'),
  loginHint('Access your workspace.', 'الدخول إلى مساحة عملك.'),
  email('Email', 'البريد الإلكتروني'),
  password('Password', 'كلمة المرور'),
  requiredField('Required field', 'حقل مطلوب'),
  showPassword('Show password', 'إظهار كلمة المرور'),
  hidePassword('Hide password', 'إخفاء كلمة المرور'),
  signingIn('Signing in…', 'جارٍ تسجيل الدخول…'),
  invalidLogin('Invalid email or password.', 'البريد الإلكتروني أو كلمة المرور غير صحيحة.'),
  sessionUnavailable('Service unavailable. Try again.', 'الخدمة غير متاحة. حاول مرة أخرى.'),
  designLab('Design Lab', 'مختبر التصميم'),
  labHint('Synthetic samples for component review. No business records.', 'عينات تجريبية لمراجعة المكونات، وليست سجلات عمل فعلية.'),
  searchSamples('Search samples', 'بحث في العينات'),
  clearSearch('Clear search', 'مسح البحث'),
  nameColumn('Name', 'الاسم'),
  referenceColumn('Reference', 'المرجع'),
  statusColumn('Status', 'الحالة'),
  noSamples('No matching samples', 'لا توجد عينات مطابقة'),
  sampleOne('Sample record A', 'سجل تجريبي أ'),
  sampleTwo('Sample record B', 'سجل تجريبي ب'),
  sampleThree('Sample record C', 'سجل تجريبي ج'),
  approved('Approved', 'معتمد'),
  inReview('In review', 'قيد المراجعة'),
  draft('Draft', 'مسودة'),
  errorSample('Error', 'خطأ'),
  infoSample('Information', 'معلومة'),
  overview('Overview', 'نظرة عامة'),
  system('System', 'النظام'),
  settings('Settings', 'الإعدادات'),
  workspace('WORKSPACE / 01', 'مساحة العمل / ٠١'),
  overviewPath('WORKSPACE / OVERVIEW', 'مساحة العمل / نظرة عامة'),
  systemPath('WORKSPACE / SYSTEM', 'مساحة العمل / النظام'),
  settingsPath('WORKSPACE / SETTINGS', 'مساحة العمل / الإعدادات'),
  overviewTitle('Work, in order.', 'عملك، بكل نظام.'),
  systemTitle('System status.', 'حالة النظام'),
  overviewSubtitle('Your workspace foundation.', 'أساس مساحة عملك.'),
  systemSubtitle('Live service checks.', 'فحص مباشر للخدمات.'),
  api('APPLICATION / API', 'التطبيق / واجهة البرمجة'),
  database('PERSISTENCE / POSTGRESQL', 'التخزين / PostgreSQL'),
  apiConnected('API connected', 'واجهة البرمجة متصلة'),
  apiUnavailable('API unavailable', 'واجهة البرمجة غير متاحة'),
  databaseReady('Database ready', 'قاعدة البيانات جاهزة'),
  databaseUnavailable('Database not ready', 'قاعدة البيانات غير جاهزة'),
  retry('Retry connection', 'إعادة فحص الاتصال'),
  independentChecks(
    'API liveness and database readiness are checked separately.',
    'يتم فحص اتصال واجهة البرمجة وجاهزية قاعدة البيانات بشكل مستقل.',
  ),
  migrationCheck(
    'Database readiness requires the current migration revision.',
    'جاهزية قاعدة البيانات تتطلب أحدث إصدار من ترحيلات النظام.',
  ),
  appearance('Appearance', 'المظهر'),
  appearanceHint('Choose your workspace appearance.', 'اختر مظهر مساحة العمل.'),
  language('Language', 'اللغة'),
  languageHint('Choose your workspace language.', 'اختر لغة مساحة العمل.'),
  localHint('Preferences are saved on this device.', 'يتم حفظ التفضيلات على هذا الجهاز.'),
  systemTheme('System', 'حسب الجهاز'),
  light('Light', 'فاتح'),
  dark('Dark', 'داكن'),
  saving('Saving preferences…', 'جارٍ حفظ التفضيلات…'),
  saveFailed('Could not save preferences. Try again.', 'تعذّر حفظ التفضيلات. حاول مرة أخرى.');

  const Copy(this.en, this.ar);

  final String en;
  final String ar;

  String of(BuildContext context) =>
      Localizations.localeOf(context).languageCode == 'ar' ? ar : en;
}
