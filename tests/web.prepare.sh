. $R/tests/peek.prepare.sh
mkdir -p $T/web $T/ff
cp "$(ls $H/ダウンロード/*.png | sed -n 1p)" $T/web/cat.png
echo '<body style="margin:0"><img src="cat.png" style="position:fixed;left:0;top:0;width:100%;height:50%"><a href="index.html"><img src="cat.png" style="position:fixed;left:0;top:50%;width:100%;height:50%"></a>' > $T/web/index.html
printf 'user_pref("browser.aboutwelcome.enabled", false);\nuser_pref("browser.shell.checkDefaultBrowser", false);\nuser_pref("datareporting.policy.dataSubmissionEnabled", false);\nuser_pref("browser.startup.homepage_override.mstone", "ignore");\nuser_pref("termsofuse.bypassNotification", true);\n' > $T/ff/user.js
