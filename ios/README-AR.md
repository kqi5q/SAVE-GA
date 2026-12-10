# Save Garage iOS (واجهة غير رسمية)
هذه إضافة للسورس الأصلي، وليست نقلاً لمحرك Python إلى iOS. يلزم كمبيوتر يشغل المحرك على الشبكة المحلية. لا تفتح المنفذ للإنترنت ولا تستخدم شبكة عامة. التطبيق لا يطلب كلمات مرور خارج واجهة المحرك الأصلية.

## بناء IPA
ارفع محتويات مجلد المشروع كاملة إلى مستودع GitHub خاص، بما فيها .github/workflows/ios.yml. افتح Actions ثم Build iOS IPA ثم Run workflow. بعد نجاح البناء نزّل SaveGarage-iOS من Artifacts وفك ZIP لتحصل على IPA غير موقع. وقّعه باستخدام iLoader؛ لم يتم اختبار التثبيت أو LiveContainer.

## تشغيل المحرك على Windows
من مجلد المشروع، افتح PowerShell:
```
py -m venv .venv
.venv\Scripts\python.exe -m pip install -r requirements.txt
ipconfig
.venv\Scripts\python.exe engine/main.py --host 192.168.1.20 --no-browser
```
استبدل IP بعنوان IPv4 للكمبيوتر. اسمح بالاتصال على الشبكة الخاصة فقط إن طلب جدار الحماية ذلك. على الآيفون، اتصل بنفس Wi-Fi وأدخل عنوان الكمبيوتر مع المنفذ 7283. يمكنك أيضاً استخدام Safari على نفس العنوان.

لم يُبن المشروع على Xcode في بيئة Linux، ولم تختبر وظائف PS5 أو تصدير الملفات عملياً. يحتفظ السورس بمحركه ورخصته وإشعاراته الأصلية.
