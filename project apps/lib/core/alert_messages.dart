const Map<String, String> kAlertMessages = {
  'wake': 'সকাল হয়েছে! ঘুম থেকে উঠে দিনের কাজ শুরু করো।',
  'prayer': 'নামাজের সময় হয়েছে। কাজ থামিয়ে নামাজ আদায় করো।',
  'gym': 'জিমের সময় হয়েছে। আজকের Workout মিস করো না।',
  'breakfast': 'সকালের নাস্তা করার সময় হয়েছে।',
  'lunch': 'দুপুরের খাবারের সময় হয়েছে।',
  'snack': 'বিকেলের নাস্তার সময় হয়েছে।',
  'dinner': 'রাতের খাবারের সময় হয়েছে।',
  'water': 'এক গ্লাস পানি পান করার সময় হয়েছে।',
  'business': 'তোমার নির্ধারিত ব্যবসায়িক কাজ শুরু করার সময় হয়েছে।',
  'sleep': 'আজকের কাজ শেষ করো। ঘুমানোর প্রস্তুতি নাও।',
  'generic': 'তোমার নির্ধারিত কাজের সময় হয়েছে।',
};

String alertMessage(String type, {String? custom}) =>
    (custom != null && custom.trim().isNotEmpty)
        ? custom
        : (kAlertMessages[type] ?? kAlertMessages['generic']!);
