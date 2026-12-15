// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Japanese (`ja`).
class AppLocalizationsJa extends AppLocalizations {
  AppLocalizationsJa([String locale = 'ja']) : super(locale);

  @override
  String get appName => 'ViesMFix';

  @override
  String get home => 'ホーム';

  @override
  String get search => '検索';

  @override
  String get watchlist => 'マイリスト';

  @override
  String get profile => 'プロフィール';

  @override
  String get settings => '設定';

  @override
  String get language => '言語';

  @override
  String get theme => 'テーマ';

  @override
  String get darkMode => 'ダークモード';

  @override
  String get lightMode => 'ライトモード';

  @override
  String get systemDefault => 'システム既定';

  @override
  String get trending => 'トレンド';

  @override
  String get popular => '人気';

  @override
  String get topRated => '高評価';

  @override
  String get upcomingMovies => '公開予定';

  @override
  String get nowPlaying => '上映中';

  @override
  String get searchMovies => '映画を検索...';

  @override
  String get noResults => '結果が見つかりません';

  @override
  String get tryDifferentSearch => '別の検索キーワードをお試しください';

  @override
  String get addToWatchlist => 'マイリストに追加';

  @override
  String get removeFromWatchlist => 'マイリストから削除';

  @override
  String get rateMovie => '映画を評価';

  @override
  String get writeReview => 'レビューを書く';

  @override
  String get share => '共有';

  @override
  String get watchTrailer => '予告編を見る';

  @override
  String get moodMatcher => '気分マッチャー';

  @override
  String get howAreYouFeeling => '今の気分は？';

  @override
  String get watchParties => 'ウォッチパーティー';

  @override
  String get createParty => 'パーティーを作成';

  @override
  String get joinParty => 'パーティーに参加';

  @override
  String get trivia => 'トリビア';

  @override
  String get startQuiz => 'クイズを始める';

  @override
  String get yourScore => 'あなたのスコア';

  @override
  String get achievements => '実績';

  @override
  String get level => 'レベル';

  @override
  String get streak => '連続記録';

  @override
  String daysStreak(int count) {
    return '$count日';
  }

  @override
  String get movieDNA => '映画DNA';

  @override
  String get yourTasteProfile => 'あなたの好みプロフィール';

  @override
  String get journal => '日記';

  @override
  String get addEntry => 'エントリーを追加';

  @override
  String get signIn => 'サインイン';

  @override
  String get signUp => 'サインアップ';

  @override
  String get signOut => 'サインアウト';

  @override
  String get email => 'メール';

  @override
  String get password => 'パスワード';

  @override
  String get forgotPassword => 'パスワードをお忘れですか？';

  @override
  String get continueWithGoogle => 'Googleで続ける';

  @override
  String get continueWithApple => 'Appleで続ける';

  @override
  String get genres => 'ジャンル';

  @override
  String get cast => 'キャスト';

  @override
  String get director => '監督';

  @override
  String get releaseDate => '公開日';

  @override
  String get runtime => '上映時間';

  @override
  String minutesShort(int count) {
    return '$count分';
  }

  @override
  String get rating => '評価';

  @override
  String get reviews => 'レビュー';

  @override
  String get similarMovies => '類似の映画';

  @override
  String get recommendations => 'おすすめ';

  @override
  String get favorites => 'お気に入り';

  @override
  String get filters => 'フィルター';

  @override
  String get sortBy => '並び替え';

  @override
  String get apply => '適用';

  @override
  String get cancel => 'キャンセル';

  @override
  String get save => '保存';

  @override
  String get delete => '削除';

  @override
  String get edit => '編集';

  @override
  String get loading => '読み込み中...';

  @override
  String get error => 'エラー';

  @override
  String get retry => '再試行';

  @override
  String get notifications => '通知';

  @override
  String get privacy => 'プライバシー';

  @override
  String get about => 'について';

  @override
  String get version => 'バージョン';

  @override
  String get logout => 'ログアウト';

  @override
  String get confirm => '確認';

  @override
  String get close => '閉じる';

  @override
  String get news => 'ニュース';

  @override
  String get newsHeadlines => '見出し';

  @override
  String get newsSearch => 'ニュースを検索';

  @override
  String get newsBookmarks => '保存した記事';

  @override
  String get newsGeneral => '一般';

  @override
  String get newsTechnology => 'テクノロジー';

  @override
  String get newsSports => 'スポーツ';

  @override
  String get newsBusiness => 'ビジネス';

  @override
  String get newsEntertainment => 'エンターテインメント';

  @override
  String get newsScience => '科学';

  @override
  String get newsHealth => '健康';

  @override
  String get newsNoArticles => 'ニュース記事が見つかりません';

  @override
  String get newsLoadFailed => 'ニュースの読み込みに失敗しました';

  @override
  String get newsSearchPlaceholder => 'ニュースを検索...';

  @override
  String get newsNoBookmarks => '保存した記事はありません';

  @override
  String get newsBookmarkHint => '記事を保存して後で読む';

  @override
  String get newsReadFullArticle => '記事全文を読む';

  @override
  String get newsShare => '記事を共有';

  @override
  String get newsRemoveBookmark => '保存から削除';

  @override
  String get newsRemoveBookmarkMessage => 'この記事を保存から削除しますか？';

  @override
  String get newsRateLimitError => 'リクエスト制限を超えました';

  @override
  String get newsConnectionError => '接続エラー';

  @override
  String get newsAuthError => '認証エラー';

  @override
  String get movies => '映画';

  @override
  String get liveSports => 'ライブスポーツ';

  @override
  String get downloads => 'ダウンロード';

  @override
  String get aiHub => 'AIハブ';

  @override
  String get noRecommendations => 'おすすめはありません。';

  @override
  String get feedLoadFailed => 'フィードの読み込みに失敗しました';
}
