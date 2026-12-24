"""Complète le AndroidManifest généré par `flutter create` (nom, réseau, sauvegarde, lien de retour bancaire)."""
import sys
from pathlib import Path

path = Path(sys.argv[1] if len(sys.argv) > 1 else "android/app/src/main/AndroidManifest.xml")
s = path.read_text()

s = s.replace('android:label="budget_app"', 'android:label="Pécule"')

if "android.permission.INTERNET" not in s:
    s = s.replace("<application", '<uses-permission android:name="android.permission.INTERNET"/>\n    <application', 1)

if "REQUEST_IGNORE_BATTERY_OPTIMIZATIONS" not in s:
    s = s.replace("<application", '<uses-permission android:name="android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS"/>\n    <application', 1)

if "android.permission.POST_NOTIFICATIONS" not in s:
    s = s.replace("<application", '<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>\n    <application', 1)

# Lien pecule://auth : retour automatique dans l'app après validation dans l'appli de la banque.
# La gestion des liens par Flutter est coupée : c'est le package app_links qui les traite.
if "pecule" not in s.split("<application", 1)[1]:
    extra = """
            <meta-data android:name="flutter_deeplinking_enabled" android:value="false"/>
            <intent-filter android:autoVerify="false">
                <action android:name="android.intent.action.VIEW"/>
                <category android:name="android.intent.category.DEFAULT"/>
                <category android:name="android.intent.category.BROWSABLE"/>
                <data android:scheme="pecule" android:host="auth"/>
            </intent-filter>
        </activity>"""
    s = s.replace("</activity>", extra, 1)

# Sauvegarde Android (Google Drive / transfert de téléphone) : la base de Pécule est sauvegardée,
# mais jamais le stockage chiffré des secrets bancaires (clé .pem, session), qui reste sur le téléphone.
if "dataExtractionRules" not in s:
    s = s.replace("<application", '<application\n        android:dataExtractionRules="@xml/data_extraction_rules"'
                  '\n        android:fullBackupContent="@xml/backup_rules"', 1)
xml = path.parent / "res" / "xml"
xml.mkdir(parents=True, exist_ok=True)
# flutter_secure_storage range ses valeurs chiffrées et sa clé emballée dans ces deux fichiers.
EXCLUDE = ('<exclude domain="sharedpref" path="FlutterSecureStorage.xml"/>\n        '
           '<exclude domain="sharedpref" path="FlutterSecureKeyStorage.xml"/>')
(xml / "data_extraction_rules.xml").write_text(
    '<?xml version="1.0" encoding="utf-8"?>\n<data-extraction-rules>\n'
    f'    <cloud-backup>\n        {EXCLUDE}\n    </cloud-backup>\n'
    f'    <device-transfer>\n        {EXCLUDE}\n    </device-transfer>\n'
    '</data-extraction-rules>\n'
)
(xml / "backup_rules.xml").write_text(
    f'<?xml version="1.0" encoding="utf-8"?>\n<full-backup-content>\n    {EXCLUDE}\n</full-backup-content>\n'
)

path.write_text(s)
print("manifest ok:", "INTERNET" in s, "pecule" in s, "dataExtractionRules" in s)
