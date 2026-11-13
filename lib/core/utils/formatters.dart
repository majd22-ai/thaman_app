/// تنسيق الأرقام المالية بدون كسور عشرية
String formatMoney(double value) => value.toStringAsFixed(0);

/// اختصار للتوافق مع الكود القديم
String money(double value) => formatMoney(value);
