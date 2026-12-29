import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';

/// Interface text. Every key has English and Arabic; a test checks the pairs.
const Map<String, (String, String)> texts = {
  'tagline': ('Care Beyond Distance', 'أمانهم أقرب إلك'),
  'signIn': ('Sign in', 'تسجيل الدخول'),
  'createAccount': ('Create account', 'إنشاء حساب'),
  'haveAccount': ('I already have an account', 'لدي حساب'),
  'tryDemo': ('Look around with demo data', 'جرّب التطبيق ببيانات تجريبية'),
  'demoBanner': ('Demo data, not a real watch', 'بيانات تجريبية وليست من ساعة حقيقية'),
  'yourName': ('Your name', 'اسمك'),
  'email': ('Email', 'البريد الإلكتروني'),
  'password': ('Password', 'كلمة المرور'),
  'passwordHint': ('At least 8 characters', '8 أحرف على الأقل'),
  'serverAddress': ('Server address', 'عنوان الخادم'),
  'privacyPolicy': ('Privacy policy', 'سياسة الخصوصية'),
  'home': ('Home', 'الرئيسية'),
  'alerts': ('Alerts', 'التنبيهات'),
  'voiceTitle': ('Voice messages', 'الرسائل الصوتية'),
  'voiceFrom': ('From {}', 'من {}'),
  'playing': ('Playing', 'قيد التشغيل'),
  'noVoice': ('No voice messages', 'لا توجد رسائل صوتية'),
  'noVoiceHelp': ('Messages recorded on the watch will appear here.', 'ستظهر هنا الرسائل المسجّلة على الساعة.'),
  'newVoice': ('New voice message', 'رسالة صوتية جديدة'),
  'brand': ('Awnak', 'عونك'),
  'more': ('More', 'المزيد'),
  'reports': ('Reports', 'التقارير'),
  'taglineLong': ('A smartwatch and app to look after the people you love', 'ساعة ذكية وتطبيق لمتابعة أحبائك'),
  'currentLocation': ('Current location', 'الموقع الحالي'),
  'safetyOk': ('All is well', 'كل شيء بخير'),
  'safetyOkHelp': ('No open alerts and the watch is connected', 'لا تنبيهات جديدة والساعة متصلة'),
  'safetyOffline': ('The watch is not connected, so alerts cannot arrive', 'الساعة غير متصلة، فلا يمكن وصول التنبيهات'),
  'safetyAway': ('Outside {}', 'خارج {}'),
  'safetyBattery': ('Charge the watch', 'اشحن الساعة'),
  'safetyNew': ('New alerts: {}', 'تنبيهات جديدة: {}'),
  'call': ('Call', 'اتصال'),
  'callFinal': ('Call the final number', 'اتصل بالرقم الأخير'),
  'call911': ('Call 911', 'اتصل بـ 911'),
  'voiceButton': ('Voice', 'رسائل صوتية'),
  'seenBy': ('Seen by {}', 'شاهده {}'),
  'alert_zone_exit': ('Left a safe zone', 'خروج من المنطقة الآمنة'),
  'alert_zone_enter': ('Back in a safe zone', 'عودة إلى المنطقة الآمنة'),
  'safetySection': ('Safety', 'الأمان'),
  'contactSection': ('Communication', 'التواصل'),
  'peopleSection': ('Family', 'العائلة'),
  'viewOnly': (
    'You can view only. The person who paired the watch can give you permission to change settings.',
    'يمكنك المشاهدة فقط. يستطيع من ربط الساعة منحك صلاحية تغيير الإعدادات.',
  ),
  'lastCallTitle': ('If nobody answers', 'إذا لم يردّ أحد'),
  'lastCallHelp': (
    'The watch calls this last, then starts again from Number 1 until someone answers.',
    'تتصل الساعة بهذا الخيار أخيراً، ثم تبدأ من الرقم 1 من جديد حتى يردّ أحد.',
  ),
  'lastNumber': ('Final SOS number', 'رقم طوارئ أخير'),
  'lastNumberHelp': ('Recommended. Avoids false emergency calls.', 'موصى به. يمنع بلاغات الطوارئ الخاطئة.'),
  'last911': ('Emergency services (911)', 'خدمات الطوارئ (911)'),
  'last911Help': ('The watch dials 911 if the family does not answer.', 'تتصل الساعة بـ 911 إذا لم تردّ العائلة.'),
  'confirm911Title': ('Let the watch call 911?', 'السماح للساعة بالاتصال بـ 911؟'),
  'confirm911': (
    'If your family numbers do not answer an SOS, the watch will really dial 911, even if the button was pressed by mistake. Do not test the SOS button while this is on. The watch only makes the call. It does not send 911 the location.',
    'إذا لم تردّ أرقام العائلة على نداء SOS، ستتصل الساعة فعلاً بـ 911 حتى لو ضُغط الزر بالخطأ. لا تجرّب زر SOS وهذا الخيار مفعّل. الساعة تجري المكالمة فقط ولا ترسل الموقع إلى 911.',
  ),
  'use911': ('Use 911', 'استخدام 911'),
  'fallNote': (
    'These calls follow the SOS button. After a possible fall, the app alerts the family first and lets you call from the alert.',
    'هذه المكالمات خاصة بزر SOS. عند احتمال سقوط، ينبّه التطبيق العائلة أولاً ويتيح الاتصال من التنبيه نفسه.',
  ),
  'voicemailNote': (
    'Turn off voicemail on these numbers. The watch may count voicemail as an answer.',
    'أوقف البريد الصوتي على هذه الأرقام، فقد تعتبره الساعة رداً.',
  ),
  'zones': ('Safe zones', 'المناطق الآمنة'),
  'zonesHelp': (
    'You get an alert when the watch leaves one of these places.',
    'يصلك تنبيه عندما تغادر الساعة أحد هذه الأماكن.',
  ),
  'zonesMode': (
    'Leaving is noticed at the next location report. Set the tracking mode to GPS to hear within about 5 minutes outdoors.',
    'يُلاحظ الخروج عند تحديث الموقع التالي. اختر وضع التتبع GPS ليصلك التنبيه خلال 5 دقائق تقريباً في الأماكن المفتوحة.',
  ),
  'noZones': ('No safe zones yet', 'لا توجد مناطق آمنة بعد'),
  'addZone': ('Add a safe zone', 'إضافة منطقة آمنة'),
  'zoneName': ('Name, for example Home', 'الاسم، مثلاً: البيت'),
  'zoneMove': ('Move the map to put the pin on the place.', 'حرّك الخريطة لتضع الدبوس على المكان.'),
  'zoneRadius': ('Radius: {} m', 'نصف القطر: {} م'),
  'zoneInside': ('Inside now', 'داخلها الآن'),
  'zoneOutside': ('Outside now', 'خارجها الآن'),
  'zoneUnknown': ('Waiting for a location', 'بانتظار الموقع'),
  'reminders': ('Reminders', 'التذكيرات'),
  'remindersHelp': (
    'The watch reminds the wearer at these times. It does not show your note and cannot tell whether the medicine was taken.',
    'تذكّر الساعة مرتديها في هذه الأوقات. لا تعرض ملاحظتك ولا تستطيع معرفة إن أُخذ الدواء.',
  ),
  'noReminders': ('No reminders yet', 'لا توجد تذكيرات بعد'),
  'addReminder': ('Add a reminder', 'إضافة تذكير'),
  'remind_medicine': ('Take medicine', 'تناول الدواء'),
  'remind_water': ('Drink water', 'شرب الماء'),
  'remind_move': ('Get up and move', 'النهوض والحركة'),
  'note': ('Note for the family (optional)', 'ملاحظة للعائلة (اختياري)'),
  'time': ('Time', 'الوقت'),
  'days': ('Days', 'الأيام'),
  'everyDay': ('Every day', 'كل يوم'),
  'watchPhone': ('Phone number of the watch', 'رقم هاتف الساعة'),
  'watchPhoneHelp': (
    'The number of the SIM card inside the watch. It is used by the Call button.',
    'رقم الشريحة الموجودة داخل الساعة. يستخدمه زر الاتصال.',
  ),
  'contacts': ('Watch contacts', 'جهات اتصال الساعة'),
  'contactsHelp': (
    'The wearer can call these people from the watch: press the orange button to pick a name, then hold it to call.',
    'يمكن لمرتدي الساعة الاتصال بهم منها: اضغط الزر البرتقالي لاختيار الاسم، ثم اضغط مطولاً للاتصال.',
  ),
  'contactsOnly': ('Only these people can call the watch', 'هؤلاء فقط يمكنهم الاتصال بالساعة'),
  'contactsOnlyHelp': (
    'Blocks unknown callers. SOS numbers still work.',
    'يمنع المتصلين المجهولين. تبقى أرقام SOS تعمل.',
  ),
  'noContacts': ('No contacts yet', 'لا توجد جهات اتصال بعد'),
  'addContact': ('Add a contact', 'إضافة جهة اتصال'),
  'name': ('Name', 'الاسم'),
  'phoneNumber': ('Phone number', 'رقم الهاتف'),
  'countItems': ('Saved: {}', 'المحفوظ: {}'),
  'caregivers': ('Caregivers', 'مقدمو الرعاية'),
  'caregiversHelp': (
    'Everyone here sees the location, health and alerts of the watch.',
    'كل من هنا يرى موقع الساعة ومؤشراتها الصحية وتنبيهاتها.',
  ),
  'you': ('(you)', '(أنت)'),
  'role_owner': ('Paired the watch', 'ربط الساعة'),
  'role_full': ('Can change settings', 'يمكنه تغيير الإعدادات'),
  'role_view': ('Can view only', 'يمكنه المشاهدة فقط'),
  'invite': ('Invite a caregiver', 'دعوة مقدّم رعاية'),
  'inviteConsent': (
    'The wearer or their legal guardian agrees that this person can see their location and wellness readings.',
    'يوافق مرتدي الساعة أو ولي أمره القانوني على أن يرى هذا الشخص موقعه وقراءاته الصحية.',
  ),
  'createCode': ('Create a code', 'إنشاء رمز'),
  'inviteCode': ('Invitation code', 'رمز الدعوة'),
  'inviteCodeHelp': (
    'Send this code to them. In their Awnak app they create an account and choose "I have an invitation code". It works once, for 24 hours.',
    'أرسل لهم هذا الرمز. ينشئون حساباً في تطبيق عونك ثم يختارون "لدي رمز دعوة". يعمل مرة واحدة خلال 24 ساعة.',
  ),
  'copy': ('Copy', 'نسخ'),
  'copied': ('Copied', 'تم النسخ'),
  'haveCode': ('I have an invitation code', 'لدي رمز دعوة'),
  'join': ('Join', 'انضمام'),
  'leave': ('Leave this watch', 'مغادرة هذه الساعة'),
  'leaveHelp': (
    'You will no longer see this watch or get its alerts.',
    'لن ترى هذه الساعة ولن تصلك تنبيهاتها بعد الآن.',
  ),
  'removePerson': ('Remove {}?', 'إزالة {}؟'),
  'stepsTitle': ('Steps', 'الخطوات'),
  'nightRest': ('Night rest', 'راحة الليل'),
  'nightRestHelp': (
    'An estimate: the longest time at night without steps. The watch does not measure sleep.',
    'تقدير: أطول مدة في الليل بدون خطوات. الساعة لا تقيس النوم.',
  ),
  'gotUp': ('Got up: {}', 'مرات النهوض: {}'),
  'noData': ('No data for this day', 'لا بيانات لهذا اليوم'),
  'dayRange': ('Lowest and highest each day', 'الأدنى والأعلى كل يوم'),
  'err_emergency_number': (
    'Emergency numbers cannot be typed here. Choose 911 under "If nobody answers".',
    'لا يمكن كتابة أرقام الطوارئ هنا. اختر 911 من "إذا لم يردّ أحد".',
  ),
  'err_family_first': (
    'Add at least one family number before choosing 911.',
    'أضف رقماً واحداً على الأقل للعائلة قبل اختيار 911.',
  ),
  'err_no_dialer': ('This device cannot make calls.', 'لا يمكن إجراء مكالمات من هذا الجهاز.'),
  'err_bad_contact': ('Enter a name and a phone number.', 'أدخل الاسم ورقم الهاتف.'),
  'err_bad_reminder': ('Choose at least one day.', 'اختر يوماً واحداً على الأقل.'),
  'err_bad_zone': ('Enter a name for the place.', 'أدخل اسماً للمكان.'),
  'err_too_many_zones': ('You can save up to 5 safe zones.', 'يمكنك حفظ 5 مناطق آمنة كحد أقصى.'),
  'err_bad_code': ('This code is wrong, used or expired.', 'الرمز غير صحيح أو مستخدم أو منتهي.'),
  'err_already_joined': ('You already have this watch.', 'هذه الساعة لديك بالفعل.'),
  'err_view_only': ('You can view only.', 'يمكنك المشاهدة فقط.'),
  'rate_normal': ('Normal', 'طبيعي'),
  'rate_slight_high': ('Slightly high', 'مرتفع قليلاً'),
  'rate_slight_low': ('Slightly low', 'منخفض قليلاً'),
  'rate_marked_high': ('High', 'مرتفع'),
  'rate_marked_low': ('Low', 'منخفض'),
  'rate_critical': ('Very dangerous', 'خطير جداً'),
  'ranges': ('What the ratings mean', 'معنى التقييم'),
  'rangesHelp': (
    'These ranges are for an adult at rest. They do not fit children under 16 or pregnancy, and a doctor may set other limits for someone with a long-term illness.',
    'هذه الحدود لشخص بالغ وهو مرتاح. لا تناسب الأطفال دون 16 سنة ولا الحمل، وقد يحدد الطبيب حدوداً أخرى لمن لديه مرض مزمن.',
  ),
  'criticalHelp': (
    'After a very dangerous reading, the watch measures again one minute later. If it is still very dangerous, or there is no second reading, all caregivers get an alert with call buttons. The watch does not call anyone by itself for a reading.',
    'بعد قراءة خطيرة جداً، تقيس الساعة مرة أخرى بعد دقيقة. إذا بقيت خطيرة جداً أو لم تصل قراءة ثانية، يصل تنبيه مع أزرار اتصال إلى جميع مقدمي الرعاية. لا تتصل الساعة بأحد من نفسها بسبب قراءة.',
  ),
  'sources': ('Sources', 'المصادر'),
  'alert_health': ('Very dangerous reading', 'قراءة خطيرة جداً'),
  'healthConfirmed': ('Measured twice', 'تم القياس مرتين'),
  'healthSingle': ('Measured once, the second try gave no reading', 'قياس واحد، ولم تنجح المحاولة الثانية'),
  'measureEvery': ('Automatic measurement', 'القياس التلقائي'),
  'measureEveryHelp': (
    'The watch measures heart rate, blood pressure and oxygen by itself. More often uses more battery.',
    'تقيس الساعة النبض والضغط والأكسجين من نفسها. القياس المتكرر يستهلك بطارية أكثر.',
  ),
  'every_0': ('Off', 'متوقف'),
  'every_60': ('Every hour', 'كل ساعة'),
  'every_180': ('Every 3 hours', 'كل 3 ساعات'),
  'every_360': ('Every 6 hours', 'كل 6 ساعات'),
  'fall': ('Fall detection', 'كشف السقوط'),
  'fallHelp': (
    'High notices falls most easily but gives more false alarms. No watch notices every fall, so the SOS button still matters.',
    'الحساسية العالية تلاحظ السقوط أكثر لكنها تعطي إنذارات خاطئة أكثر. لا تلاحظ أي ساعة كل سقوط، لذلك يبقى زر SOS مهماً.',
  ),
  'fall_unset': ('Not chosen yet, the watch uses its own setting', 'لم يُحدَّد بعد، تستخدم الساعة إعدادها الخاص'),
  'fall_off': ('Off', 'متوقف'),
  'fall_low': ('Low sensitivity', 'حساسية منخفضة'),
  'fall_medium': ('Medium sensitivity', 'حساسية متوسطة'),
  'fall_high': ('High sensitivity', 'حساسية عالية'),
  'fallWaiting': ('Waiting for the watch to confirm', 'بانتظار تأكيد الساعة'),
  'fallFailed': ('The watch did not confirm. Choose again.', 'لم تؤكد الساعة. اختر مرة أخرى.'),
  'fallConfirmed': ('Confirmed by the watch', 'أكدتها الساعة'),
  'spoken': ('Say it aloud on the watch', 'قولها بالصوت على الساعة'),
  'spokenHelp': (
    'The watch only shows an alarm clock. One minute before it rings, a voice message says what it is for. Tap a reminder to record it in your own voice.',
    'تعرض الساعة منبهاً فقط. قبل رنينه بدقيقة تقول رسالة صوتية سبب التذكير. اضغط على أي تذكير لتسجيلها بصوتك.',
  ),
  'clipTitle': ('Voice message on the watch', 'الرسالة الصوتية على الساعة'),
  'clipHelp': (
    'Record up to 10 seconds in your own voice, for example the name of the medicine. It plays one minute before the alarm.',
    'سجّل حتى 10 ثوانٍ بصوتك، مثلاً اسم الدواء. تُشغَّل قبل المنبه بدقيقة.',
  ),
  'clipDefault': ('Default voice', 'الصوت الافتراضي'),
  'clipOwn': ('Your recording', 'تسجيلك'),
  'record': ('Record your voice', 'تسجيل صوتك'),
  'recordAgain': ('Record again', 'إعادة التسجيل'),
  'recording': ('Recording. Speak close to the phone.', 'جارٍ التسجيل. تحدّث قريباً من الهاتف.'),
  'stopRecording': ('Stop', 'إيقاف'),
  'listen': ('Listen', 'استماع'),
  'stopListening': ('Stop listening', 'إيقاف الاستماع'),
  'useDefault': ('Use the default voice', 'استخدام الصوت الافتراضي'),
  'editReminder': ('Edit reminder', 'تعديل التذكير'),
  'spokenOff': (
    'Voice is turned off for all reminders. Turn on "Say it aloud on the watch" in the list.',
    'الصوت متوقف لكل التذكيرات. فعّل "قولها بالصوت على الساعة" من القائمة.',
  ),
  'err_no_microphone': (
    'Allow the microphone for Awnak in the phone settings, then try again.',
    'اسمح لتطبيق عونك باستخدام الميكروفون من إعدادات الهاتف ثم حاول مرة أخرى.',
  ),
  'err_recording_failed': ('Recording did not work. Try again.', 'لم ينجح التسجيل. حاول مرة أخرى.'),
  'err_empty_recording': (
    'No voice was heard. Record again, closer to the phone.',
    'لم يُسمع أي صوت. سجّل مرة أخرى بالقرب من الهاتف.',
  ),
  'err_bad_recording': ('This recording cannot be used. Record again.', 'لا يمكن استخدام هذا التسجيل. سجّل مرة أخرى.'),
  'tryVoice': ('Play it on the watch now', 'تشغيلها على الساعة الآن'),
  'voiceOffline': ('The watch is not connected.', 'الساعة غير متصلة.'),
  'pairTitle': ('Pair a watch', 'ربط ساعة'),
  'pairIntro': (
    'Enter the 15-digit IMEI from the QR label on the box. It is also in the watch\'s power-off menu.',
    'أدخل رقم IMEI المكوّن من 15 خانة من ملصق QR على العلبة. تجده أيضاً في قائمة إيقاف التشغيل على الساعة.',
  ),
  'imei': ('Watch IMEI', 'رقم IMEI للساعة'),
  'scan': ('Scan the QR label', 'مسح ملصق QR'),
  'scanFailed': (
    'The camera is not available. Allow camera access, or type the IMEI.',
    'الكاميرا غير متاحة. اسمح باستخدام الكاميرا أو اكتب رقم IMEI.',
  ),
  'wearerName': ('Who wears it?', 'من يرتدي الساعة؟'),
  'wearerHint': ('For example: Mama', 'مثلاً: ماما'),
  'consent': (
    'The wearer or their legal guardian agrees to share location and wellness readings with me.',
    'يوافق مرتدي الساعة أو ولي أمره القانوني على مشاركة الموقع وقراءات الصحة معي.',
  ),
  'pair': ('Pair watch', 'ربط الساعة'),
  'connected': ('Connected', 'متصلة'),
  'notConnected': ('Not connected', 'غير متصلة'),
  'neverConnected': ('Waiting for the first connection', 'بانتظار أول اتصال'),
  'neverConnectedHelp': (
    'The watch has not reached Awnak yet. Check that it is on, has mobile data, and is set to the Awnak server.',
    'لم تتصل الساعة بعونك بعد. تأكد أنها تعمل وفيها بيانات خلوية ومضبوطة على خادم عونك.',
  ),
  'lastSeen': ('Last contact {}', 'آخر اتصال {}'),
  'battery': ('Battery', 'البطارية'),
  'steps': ('Steps today', 'خطوات اليوم'),
  'location': ('Location', 'الموقع'),
  'gpsFix': ('GPS position', 'موقع عبر GPS'),
  'approximate': ('Approximate, within about {} m', 'تقريبي، ضمن {} متر تقريباً'),
  'updated': ('Updated {}', 'آخر تحديث {}'),
  'oldLocation': ('This location is old', 'هذا الموقع قديم'),
  'noLocation': ('No location yet', 'لا يوجد موقع بعد'),
  'noLocationHelp': (
    'Tap Locate now while the watch is outdoors. It turns on GPS for a few minutes.',
    'اضغط "حدّد الموقع" والساعة في مكان مفتوح. سيعمل GPS لبضع دقائق.',
  ),
  'noFix': (
    'The watch answered {} but has no GPS signal. Take it outside, with open sky, for a few minutes.',
    'ردّت الساعة {} لكن بدون إشارة GPS. خذها إلى مكان مفتوح تحت السماء لبضع دقائق.',
  ),
  'locateNow': ('Locate now', 'حدّد الموقع'),
  'locating': ('Asking the watch…', 'جارٍ سؤال الساعة…'),
  'openMaps': ('Open in Maps', 'فتح في الخرائط'),
  'heart_rate': ('Heart rate', 'نبض القلب'),
  'blood_pressure': ('Blood pressure', 'ضغط الدم'),
  'spo2': ('Blood oxygen', 'أكسجين الدم'),
  'bpm': ('bpm', 'نبضة/د'),
  'measure': ('Measure', 'قياس'),
  'measuring': ('Measuring…', 'جارٍ القياس…'),
  'noReading': ('No reading yet', 'لا قراءة بعد'),
  'notMedical': (
    'For reference only, not medical advice. In an emergency call 911.',
    'للاطلاع فقط وليست استشارة طبية. في الطوارئ اتصل على 911.',
  ),
  'sentToWatch': ('Sent to the watch', 'تم الإرسال إلى الساعة'),
  'watchOffline': (
    'The watch is not connected. It will get this if it reconnects within 10 minutes.',
    'الساعة غير متصلة. سيصلها الطلب إذا اتصلت خلال 10 دقائق.',
  ),
  'savedForLater': ('Saved. The watch will get this when it reconnects.', 'تم الحفظ. سيصل إلى الساعة عند اتصالها.'),
  'alert_sos': ('SOS pressed', 'نداء استغاثة SOS'),
  'alert_fall': ('Possible fall', 'احتمال سقوط'),
  'alert_not_worn': ('Watch not worn', 'الساعة غير ملبوسة'),
  'alert_low_battery': ('Low battery', 'البطارية منخفضة'),
  'alert_other': ('Watch alert', 'تنبيه من الساعة'),
  'positionFrom': ('Position from {}', 'الموقع من {}'),
  'noPosition': ('No position with this alert', 'لا يوجد موقع مع هذا التنبيه'),
  'noAlerts': ('No alerts', 'لا توجد تنبيهات'),
  'noAlertsHelp': (
    'SOS, falls and low battery will appear here.',
    'ستظهر هنا نداءات الاستغاثة والسقوط وانخفاض البطارية.',
  ),
  'markSeen': ('Mark as seen', 'تمت المشاهدة'),
  'watchSection': ('Watch', 'الساعة'),
  'accountSection': ('Account', 'الحساب'),
  'sosNumbers': ('SOS numbers', 'أرقام الطوارئ SOS'),
  'sosNumbersHelp': (
    'When the button is held for 3 seconds, the watch calls these one after the other. Put the closest family first.',
    'عند الضغط على الزر لمدة 3 ثوانٍ، تتصل الساعة بهذه الأرقام بالتتابع. ضع أقرب أفراد العائلة أولاً.',
  ),
  'numberN': ('Number {}', 'الرقم {}'),
  'notSet': ('Not set', 'غير محدد'),
  'trackingMode': ('Tracking mode', 'وضع التتبع'),
  'mode_normal': ('Normal', 'عادي'),
  'mode_normal_help': ('Every 15 minutes, no GPS', 'كل 15 دقيقة، بدون GPS'),
  'mode_saving': ('Power saving', 'توفير الطاقة'),
  'mode_saving_help': ('Every hour, no GPS', 'كل ساعة، بدون GPS'),
  'mode_gps': ('GPS', 'GPS'),
  'mode_gps_help': ('Every 5 minutes with GPS, uses more battery', 'كل 5 دقائق مع GPS، يستهلك بطارية أكثر'),
  'mode_emergency': ('Emergency', 'طوارئ'),
  'mode_emergency_help': (
    'Every minute with GPS, drains the battery quickly',
    'كل دقيقة مع GPS، يستنزف البطارية بسرعة',
  ),
  'waitingForWatch': ('Waiting for the watch', 'بانتظار الساعة'),
  'unconfirmed': ('The watch did not confirm this. Save it again.', 'لم تؤكد الساعة هذا الإعداد. احفظه مرة أخرى.'),
  'rename': ('Wearer name', 'اسم مرتدي الساعة'),
  'addWatch': ('Pair another watch', 'ربط ساعة أخرى'),
  'unpair': ('Remove this watch', 'إزالة هذه الساعة'),
  'unpairHelp': (
    'This deletes all its history here, for every caregiver. Numbers already saved on the watch stay on it, so clear the SOS numbers first if someone else will use it.',
    'سيُحذف كل سجلها هنا لجميع مقدمي الرعاية. تبقى الأرقام المحفوظة على الساعة نفسها، فامسح أرقام SOS أولاً إذا كان شخص آخر سيستخدمها.',
  ),
  'remove': ('Remove', 'إزالة'),
  'language': ('Language', 'اللغة'),
  'pushOff': (
    'Notifications are off. Alerts show only while the app is open.',
    'الإشعارات متوقفة. تظهر التنبيهات فقط والتطبيق مفتوح.',
  ),
  'signOut': ('Sign out', 'تسجيل الخروج'),
  'deleteAccount': ('Delete account', 'حذف الحساب'),
  'deleteHelp': (
    'This permanently deletes your account, your watches and their history. Enter your password to confirm.',
    'سيُحذف حسابك وساعاتك وسجلها نهائياً. أدخل كلمة المرور للتأكيد.',
  ),
  'delete': ('Delete', 'حذف'),
  'save': ('Save', 'حفظ'),
  'cancel': ('Cancel', 'إلغاء'),
  'retry': ('Try again', 'إعادة المحاولة'),
  'justNow': ('just now', 'الآن'),
  'minutesAgo': ('{} min ago', 'قبل {} دقيقة'),
  'hoursAgo': ('{} h ago', 'قبل {} ساعة'),
  'required': ('Required', 'مطلوب'),
  'err_offline': (
    'No connection to Awnak. Showing the last known data.',
    'لا يوجد اتصال بعونك. تظهر آخر بيانات معروفة.',
  ),
  'err_network': (
    'Could not reach the server. Check your internet connection.',
    'تعذر الوصول إلى الخادم. تحقق من اتصال الإنترنت.',
  ),
  'err_wrong_login': ('The email or password is wrong.', 'البريد أو كلمة المرور غير صحيحة.'),
  'err_wrong_password': ('The password is wrong.', 'كلمة المرور غير صحيحة.'),
  'err_email_taken': ('This email already has an account. Sign in instead.', 'هذا البريد لديه حساب. سجّل الدخول.'),
  'err_bad_email': ('Enter a valid email address.', 'أدخل بريداً إلكترونياً صحيحاً.'),
  'err_short_password': ('Use at least 8 characters.', 'استخدم 8 أحرف على الأقل.'),
  'err_bad_imei': ('The IMEI must have 15 digits.', 'يجب أن يتكون IMEI من 15 خانة.'),
  'err_watch_taken': (
    'This watch is paired to another account. Ask that person for an invitation code.',
    'هذه الساعة مرتبطة بحساب آخر. اطلب من صاحبه رمز دعوة.',
  ),
  'err_bad_number': (
    'Enter digits only, with an optional + at the start.',
    'أدخل أرقاماً فقط مع + اختيارية في البداية.',
  ),
  'err_playback': ('This recording could not be played.', 'تعذر تشغيل هذا التسجيل.'),
  'err_too_many_attempts': ('Too many attempts. Wait 15 minutes.', 'محاولات كثيرة. انتظر 15 دقيقة.'),
  'err_bad_server': ('Enter an address that starts with https://', 'أدخل عنواناً يبدأ بـ https://'),
  'err_server_error': ('Something went wrong on the server. Try again.', 'حدث خطأ في الخادم. حاول مرة أخرى.'),
};

class S {
  const S(this.arabic);
  final bool arabic;

  static S of(BuildContext context) => S(Localizations.localeOf(context).languageCode == 'ar');

  String call(String key, [Object? value]) {
    final (en, ar) = texts[key]!;
    final text = arabic ? ar : en;
    return value == null ? text : text.replaceFirst('{}', '$value');
  }

  /// Alerts from a newer server than this app get a general title.
  String alert(String kind) => call(texts.containsKey('alert_$kind') ? 'alert_$kind' : 'alert_other');

  String error(String code) => call(texts.containsKey('err_$code') ? 'err_$code' : 'err_server_error');

  String duration(int minutes) =>
      arabic ? '${minutes ~/ 60} س ${minutes % 60} د' : '${minutes ~/ 60} h ${minutes % 60} min';

  String clock(DateTime t) => '\u2066${intl.DateFormat('HH:mm', 'en').format(t)}\u2069';

  String weekday(DateTime t) => intl.DateFormat.EEEE(arabic ? 'ar' : 'en').format(t);

  /// 1 is Monday, 7 is Sunday.
  String dayName(int day) {
    final date = DateTime(2024, 1, day); // the 1st was a Monday
    return arabic ? intl.DateFormat.EEEE('ar').format(date) : intl.DateFormat.E('en').format(date);
  }

  String ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return call('justNow');
    if (d.inMinutes < 60) return call('minutesAgo', d.inMinutes);
    if (d.inHours < 24) return call('hoursAgo', d.inHours);
    return intl.DateFormat('d/M/yyyy HH:mm', 'en').format(t);
  }
}
