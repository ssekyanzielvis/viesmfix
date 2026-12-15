// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for German (`de`).
class AppLocalizationsDe extends AppLocalizations {
  AppLocalizationsDe([String locale = 'de']) : super(locale);

  @override
  String get appName => 'ViesMFix';

  @override
  String get home => 'Startseite';

  @override
  String get search => 'Suchen';

  @override
  String get watchlist => 'Merkliste';

  @override
  String get profile => 'Profil';

  @override
  String get settings => 'Einstellungen';

  @override
  String get language => 'Sprache';

  @override
  String get theme => 'Design';

  @override
  String get darkMode => 'Dunkler Modus';

  @override
  String get lightMode => 'Heller Modus';

  @override
  String get systemDefault => 'Systemstandard';

  @override
  String get trending => 'Im Trend';

  @override
  String get popular => 'Beliebt';

  @override
  String get topRated => 'Am Besten Bewertet';

  @override
  String get upcomingMovies => 'Demnächst';

  @override
  String get nowPlaying => 'Jetzt im Kino';

  @override
  String get searchMovies => 'Filme suchen...';

  @override
  String get noResults => 'Keine Ergebnisse gefunden';

  @override
  String get tryDifferentSearch => 'Versuchen Sie einen anderen Suchbegriff';

  @override
  String get addToWatchlist => 'Zur Merkliste Hinzufügen';

  @override
  String get removeFromWatchlist => 'Von Merkliste Entfernen';

  @override
  String get rateMovie => 'Film Bewerten';

  @override
  String get writeReview => 'Bewertung Schreiben';

  @override
  String get share => 'Teilen';

  @override
  String get watchTrailer => 'Trailer Ansehen';

  @override
  String get moodMatcher => 'Stimmungs-Finder';

  @override
  String get howAreYouFeeling => 'Wie fühlen Sie sich?';

  @override
  String get watchParties => 'Film-Partys';

  @override
  String get createParty => 'Party Erstellen';

  @override
  String get joinParty => 'Party Beitreten';

  @override
  String get trivia => 'Quiz';

  @override
  String get startQuiz => 'Quiz Starten';

  @override
  String get yourScore => 'Ihre Punktzahl';

  @override
  String get achievements => 'Erfolge';

  @override
  String get level => 'Stufe';

  @override
  String get streak => 'Serie';

  @override
  String daysStreak(int count) {
    return '$count Tage';
  }

  @override
  String get movieDNA => 'Film-DNA';

  @override
  String get yourTasteProfile => 'Ihr Geschmacksprofil';

  @override
  String get journal => 'Tagebuch';

  @override
  String get addEntry => 'Eintrag Hinzufügen';

  @override
  String get signIn => 'Anmelden';

  @override
  String get signUp => 'Registrieren';

  @override
  String get signOut => 'Abmelden';

  @override
  String get email => 'E-Mail';

  @override
  String get password => 'Passwort';

  @override
  String get forgotPassword => 'Passwort Vergessen?';

  @override
  String get continueWithGoogle => 'Mit Google Fortfahren';

  @override
  String get continueWithApple => 'Mit Apple Fortfahren';

  @override
  String get genres => 'Genres';

  @override
  String get cast => 'Besetzung';

  @override
  String get director => 'Regisseur';

  @override
  String get releaseDate => 'Veröffentlichungsdatum';

  @override
  String get runtime => 'Laufzeit';

  @override
  String minutesShort(int count) {
    return '${count}m';
  }

  @override
  String get rating => 'Bewertung';

  @override
  String get reviews => 'Rezensionen';

  @override
  String get similarMovies => 'Ähnliche Filme';

  @override
  String get recommendations => 'Empfehlungen';

  @override
  String get favorites => 'Favoriten';

  @override
  String get filters => 'Filter';

  @override
  String get sortBy => 'Sortieren Nach';

  @override
  String get apply => 'Anwenden';

  @override
  String get cancel => 'Abbrechen';

  @override
  String get save => 'Speichern';

  @override
  String get delete => 'Löschen';

  @override
  String get edit => 'Bearbeiten';

  @override
  String get loading => 'Laden...';

  @override
  String get error => 'Fehler';

  @override
  String get retry => 'Wiederholen';

  @override
  String get notifications => 'Benachrichtigungen';

  @override
  String get privacy => 'Datenschutz';

  @override
  String get about => 'Über';

  @override
  String get version => 'Version';

  @override
  String get logout => 'Abmelden';

  @override
  String get confirm => 'Bestätigen';

  @override
  String get close => 'Schließen';

  @override
  String get news => 'Nachrichten';

  @override
  String get newsHeadlines => 'Schlagzeilen';

  @override
  String get newsSearch => 'Nachrichten suchen';

  @override
  String get newsBookmarks => 'Gespeicherte Artikel';

  @override
  String get newsGeneral => 'Allgemein';

  @override
  String get newsTechnology => 'Technologie';

  @override
  String get newsSports => 'Sport';

  @override
  String get newsBusiness => 'Wirtschaft';

  @override
  String get newsEntertainment => 'Unterhaltung';

  @override
  String get newsScience => 'Wissenschaft';

  @override
  String get newsHealth => 'Gesundheit';

  @override
  String get newsNoArticles => 'Keine Nachrichtenartikel gefunden';

  @override
  String get newsLoadFailed => 'Nachrichten konnten nicht geladen werden';

  @override
  String get newsSearchPlaceholder => 'Nachrichten suchen...';

  @override
  String get newsNoBookmarks => 'Noch keine Lesezeichen';

  @override
  String get newsBookmarkHint => 'Artikel speichern, um sie später zu lesen';

  @override
  String get newsReadFullArticle => 'Vollständigen Artikel lesen';

  @override
  String get newsShare => 'Artikel teilen';

  @override
  String get newsRemoveBookmark => 'Lesezeichen entfernen';

  @override
  String get newsRemoveBookmarkMessage =>
      'Diesen Artikel aus den Lesezeichen entfernen?';

  @override
  String get newsRateLimitError => 'Ratenlimit überschritten';

  @override
  String get newsConnectionError => 'Verbindungsfehler';

  @override
  String get newsAuthError => 'Authentifizierungsfehler';

  @override
  String get movies => 'Filme';

  @override
  String get liveSports => 'Live-Sport';

  @override
  String get downloads => 'Downloads';

  @override
  String get aiHub => 'KI-Hub';

  @override
  String get noRecommendations => 'Keine Empfehlungen verfügbar.';

  @override
  String get feedLoadFailed => 'Feed konnte nicht geladen werden';
}
