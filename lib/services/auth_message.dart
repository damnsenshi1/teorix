import '../core/app_localizations.dart';

/// Sunucunun İngilizce hata kodunu kullanıcının dilinde, ne yapacağını söyleyen cümleye çevirir.
String authMessage(String code) {
  final c = code.toLowerCase(), t = TxText.pick;
  bool has(String s) => c.contains(s);
  if (has('invalid_credentials') || has('invalid login')) return t('E-posta ya da şifre yanlış.', 'E-mail of wachtwoord klopt niet.', 'E-Mail oder Passwort ist falsch.', 'Wrong email or password.');
  if (has('email_not_confirmed') || has('not confirmed')) return t('Önce e-postana gelen onay bağlantısına dokun.', 'Tik eerst op de bevestigingslink in je e-mail.', 'Tippe zuerst auf den Bestätigungslink in deiner E-Mail.', 'Tap the confirmation link in your email first.');
  if (has('already')) return t('Bu e-postayla bir hesap var. Giriş yapmayı dene.', 'Er is al een account met dit e-mailadres. Probeer in te loggen.', 'Mit dieser E-Mail gibt es schon ein Konto. Versuche dich anzumelden.', 'An account with this email already exists. Try signing in.');
  if (has('weak_password') || has('password should')) return t('Şifre çok zayıf. Daha uzun bir şifre seç.', 'Het wachtwoord is te zwak. Kies een langer wachtwoord.', 'Das Passwort ist zu schwach. Wähle ein längeres.', 'That password is too weak. Choose a longer one.');
  if (has('rate_limit') || has('rate limit') || has('security purposes')) return t('Çok sık denendi. Birkaç dakika sonra tekrar dene.', 'Te vaak geprobeerd. Probeer het over een paar minuten opnieuw.', 'Zu viele Versuche. Versuche es in ein paar Minuten erneut.', 'Too many attempts. Try again in a few minutes.');
  if (has('invalid') && has('email') || has('validate email')) return t('E-posta adresi geçerli değil.', 'Het e-mailadres is niet geldig.', 'Die E-Mail-Adresse ist ungültig.', 'That email address is not valid.');
  if (has('provider') || has('oauth')) return t('Bu giriş yöntemi şu an kapalı. E-posta ile giriş yapabilir ya da misafir devam edebilirsin.', 'Deze inlogmethode is nu niet beschikbaar. Gebruik e-mail of ga door als gast.', 'Diese Anmeldung ist gerade nicht verfügbar. Nutze E-Mail oder fahre als Gast fort.', 'This sign-in method is unavailable right now. Use email or continue as a guest.');
  if (has('cloud_not_configured')) return t('Hesap sistemi şu an açılamadı. Misafir olarak devam edebilirsin.', 'Accounts zijn nu niet beschikbaar. Je kunt doorgaan als gast.', 'Konten sind gerade nicht verfügbar. Du kannst als Gast fortfahren.', 'Accounts are unavailable right now. You can continue as a guest.');
  if (has('connection_error')) return t('İnternete bağlanılamadı. Bağlantını kontrol edip tekrar dene.', 'Geen verbinding. Controleer je internet en probeer opnieuw.', 'Keine Verbindung. Prüfe dein Internet und versuche es erneut.', 'No connection. Check your internet and try again.');
  return t('İşlem tamamlanamadı. Tekrar dene. ($code)', 'Het is niet gelukt. Probeer opnieuw. ($code)', 'Das hat nicht geklappt. Versuche es erneut. ($code)', 'That did not work. Try again. ($code)');
}
