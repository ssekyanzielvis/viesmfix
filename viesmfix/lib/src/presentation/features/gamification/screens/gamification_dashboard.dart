import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../services/api/backend_api_service.dart';

/// Live Gamification Hub: XP, Levels, Streaks, Quiz Targets, Free Watching Hours
/// Wallet, Unlocked Badges, and Real Leaderboards.
class GamificationDashboard extends ConsumerStatefulWidget {
  const GamificationDashboard({super.key});

  @override
  ConsumerState<GamificationDashboard> createState() =>
      _GamificationDashboardState();
}

class _GamificationDashboardState extends ConsumerState<GamificationDashboard>
    with SingleTickerProviderStateMixin {
  final BackendApiService _api = BackendApiService.instance;
  late TabController _tabController;

  bool _loading = true;
  String? _error;
  Map<String, dynamic> _profile = {};
  List<Map<String, dynamic>> _quizzes = [];
  List<Map<String, dynamic>> _leaderboard = [];
  List<Map<String, dynamic>> _challenges = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _loadAll();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _api.getGamificationProfile(),
        _api.getPublishedQuizzes(),
        _api.getGamificationLeaderboard(),
        _api.getGamificationChallenges(),
      ]);
      if (!mounted) return;
      setState(() {
        _profile = results[0] as Map<String, dynamic>;
        _quizzes = results[1] as List<Map<String, dynamic>>;
        _leaderboard = results[2] as List<Map<String, dynamic>>;
        _challenges = results[3] as List<Map<String, dynamic>>;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Unable to connect to Gamification service. Pull to refresh.';
        _loading = false;
      });
    }
  }

  Future<void> _dailyCheckIn() async {
    try {
      final res = await _api.checkInGamificationStreak();
      final added = (res['xp_added'] as num?)?.toInt() ?? 0;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            added > 0
                ? 'Daily streak checked in! +$added XP earned.'
                : 'Already checked in today (${res['current_streak'] ?? 0}d streak).',
          ),
        ),
      );
      await _loadAll();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not check in right now.')),
      );
    }
  }

  Future<void> _openQuizPlayer(Map<String, dynamic> summary) async {
    final quizId = (summary['id'] as num?)?.toInt();
    if (quizId == null) return;
    try {
      final fullQuiz = await _api.getQuizForPlay(quizId);
      if (fullQuiz == null || !mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => _QuizPlayScreen(
            quiz: fullQuiz,
            api: _api,
            onCompleted: _loadAll,
          ),
        ),
      );
      await _loadAll();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to load quiz questions.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Your Progress & Rewards'),
        actions: [
          IconButton(
            tooltip: 'Daily Check-In',
            icon: const Icon(Icons.local_fire_department_rounded),
            onPressed: _dailyCheckIn,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: false,
          labelStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
          unselectedLabelStyle: const TextStyle(fontSize: 11.5),
          tabs: const [
            Tab(text: 'Overview', icon: Icon(Icons.dashboard, size: 20)),
            Tab(text: 'Badges', icon: Icon(Icons.emoji_events, size: 20)),
            Tab(text: 'Ranks', icon: Icon(Icons.leaderboard, size: 20)),
            Tab(text: 'Free Hours', icon: Icon(Icons.card_giftcard, size: 20)),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.cloud_off, size: 48, color: Colors.grey),
                        const SizedBox(height: 12),
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 16),
                        ElevatedButton(onPressed: _loadAll, child: const Text('Retry')),
                      ],
                    ),
                  ),
                )
              : TabBarView(
                  controller: _tabController,
                  children: [
                    _buildOverviewTab(theme),
                    _buildBadgesTab(theme),
                    _buildLeaderboardTab(theme),
                    _buildRewardsTab(theme),
                  ],
                ),
    );
  }

  Widget _buildOverviewTab(ThemeData theme) {
    final level = (_profile['level'] as num?)?.toInt() ?? 1;
    final levelTitle = _profile['level_title']?.toString() ?? 'Beginner';
    final totalXp = (_profile['total_xp'] as num?)?.toInt() ?? 0;
    final nextXp = (_profile['next_level_xp'] as num?)?.toInt() ?? 500;
    final progress = ((_profile['level_progress'] as num?) ?? 0.0).toDouble().clamp(0.0, 1.0);
    final streak = (_profile['current_streak'] as num?)?.toInt() ?? 0;
    final freeHours = ((_profile['free_watch_hours_balance'] as num?) ?? 0.0).toDouble();

    return RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Level & XP Card
          Card(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [theme.colorScheme.primary, theme.colorScheme.secondary],
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 30,
                        backgroundColor: Colors.white,
                        child: Text(
                          'L$level',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Level $level • $levelTitle',
                              style: theme.textTheme.titleLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 4),
                            Text('$totalXp XP / $nextXp XP', style: const TextStyle(color: Colors.white70)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 8,
                      backgroundColor: Colors.white24,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Free Watching Hours + Streak Row
          Row(
            children: [
              Expanded(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.card_giftcard, color: Colors.greenAccent, size: 18),
                            SizedBox(width: 6),
                            Flexible(child: Text('Free Watch Hours', style: TextStyle(fontSize: 12))),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${freeHours.toStringAsFixed(1)} hrs',
                          style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold, color: Colors.greenAccent),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.local_fire_department, color: Colors.orangeAccent, size: 18),
                            SizedBox(width: 6),
                            Flexible(child: Text('Active Streak', style: TextStyle(fontSize: 12))),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '$streak days',
                          style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold, color: Colors.orangeAccent),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Target Quizzes Section
          Text(
            'Movie & Series Quizzes (Earn Free Hours)',
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          if (_quizzes.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text('No published quizzes available yet. Check back after an admin publishes a challenge!'),
              ),
            )
          else
            ..._quizzes.map((q) {
              final target = (q['target_score_pct'] as num?) ?? 100;
              final hrs = (q['free_watch_hours_reward'] as num?) ?? 2.0;
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.quiz_outlined)),
                  title: Text(q['title']?.toString() ?? 'Quiz', maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                    '${q['question_count'] ?? 0} Questions • Target ${target.toStringAsFixed(0)}% → +${hrs.toStringAsFixed(1)}h Free Watch',
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: ElevatedButton(
                    onPressed: () => _openQuizPlayer(q),
                    child: const Text('Play'),
                  ),
                ),
              );
            }),

          if (_challenges.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('Daily Challenges', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ..._challenges.map((c) => Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: const Icon(Icons.star, color: Colors.amber),
                    title: Text(c['title']?.toString() ?? ''),
                    subtitle: Text('+${c['xp_reward'] ?? 0} XP${((c['free_hours_reward'] as num?) ?? 0) > 0 ? ' • +${c['free_hours_reward']}h Free Watch' : ''}'),
                  ),
                )),
          ],
        ],
      ),
    );
  }

  Widget _buildBadgesTab(ThemeData theme) {
    final badges = ((_profile['badges'] as List?) ?? []).cast<Map<String, dynamic>>();
    if (badges.isEmpty) {
      return const Center(child: Text('No badges configured yet.'));
    }
    return RefreshIndicator(
      onRefresh: _loadAll,
      child: GridView.builder(
        padding: const EdgeInsets.all(16),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 0.95,
        ),
        itemCount: badges.length,
        itemBuilder: (_, idx) {
          final b = badges[idx];
          final unlocked = b['is_unlocked'] == true;
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    unlocked ? Icons.emoji_events : Icons.lock_outline,
                    size: 36,
                    color: unlocked ? Colors.amber : Colors.grey,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    b['name']?.toString() ?? '',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    b['description']?.toString() ?? '',
                    textAlign: TextAlign.center,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: Colors.white70),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildLeaderboardTab(ThemeData theme) {
    final myId = _profile['user_id']?.toString();
    if (_leaderboard.isEmpty) {
      return RefreshIndicator(
        onRefresh: _loadAll,
        child: ListView(
          children: const [
            Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: Text('No leaderboard scores recorded yet. Complete a quiz to claim #1!')),
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _leaderboard.length,
        itemBuilder: (_, idx) {
          final r = _leaderboard[idx];
          final isMe = myId != null && r['user_id'] == myId;
          return Card(
            color: isMe ? theme.colorScheme.primaryContainer.withValues(alpha: 0.35) : null,
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: CircleAvatar(child: Text('#${r['rank']}')),
              title: Text('${r['display_name']}${isMe ? ' (You)' : ''}'),
              subtitle: Text('L${r['level']} • ${r['level_title']} • ${r['quizzes_completed']} quizzes'),
              trailing: Text('${r['total_xp']} XP', style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          );
        },
      ),
    );
  }

  Widget _buildRewardsTab(ThemeData theme) {
    final freeHours = ((_profile['free_watch_hours_balance'] as num?) ?? 0.0).toDouble();
    final rewards = ((_profile['watch_hour_rewards'] as List?) ?? []).cast<Map<String, dynamic>>();
    final targets = ((_profile['active_targets'] as List?) ?? []).cast<Map<String, dynamic>>();

    return RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Your Free Watching Hours Balance', style: TextStyle(fontSize: 13)),
                  const SizedBox(height: 6),
                  Text(
                    '${freeHours.toStringAsFixed(1)} Hours Unlocked',
                    style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold, color: Colors.greenAccent),
                  ),
                  if (_profile['free_watch_expires_at'] != null)
                    Text('Expires: ${_profile['free_watch_expires_at'].toString().split('T').first}', style: const TextStyle(fontSize: 12)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text('How to Unlock More Free Hours', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          if (targets.isEmpty)
            const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('No active quiz targets published yet.')))
          else
            ...targets.map((t) => Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: const Icon(Icons.track_changes, color: Colors.amber),
                    title: Text(t['title']?.toString() ?? ''),
                    subtitle: Text('Target: Score ${(t['target_score_pct'] as num).toStringAsFixed(0)}%+ → Earn +${t['free_watch_hours_reward']}h Free Watching'),
                    trailing: TextButton(
                      onPressed: () => _openQuizPlayer({'id': t['quiz_id']}),
                      child: const Text('Start'),
                    ),
                  ),
                )),
          if (rewards.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('Unlocked Rewards History', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ...rewards.map((rw) => Card(
                  child: ListTile(
                    leading: const Icon(Icons.check_circle, color: Colors.greenAccent),
                    title: Text('+${rw['hours_granted']} Free Watching Hours'),
                    subtitle: Text('${rw['quiz_title'] ?? ''} • ${rw['reason'] ?? ''}'),
                  ),
                )),
          ],
        ],
      ),
    );
  }
}

class _QuizPlayScreen extends StatefulWidget {
  final Map<String, dynamic> quiz;
  final BackendApiService api;
  final Future<void> Function() onCompleted;

  const _QuizPlayScreen({required this.quiz, required this.api, required this.onCompleted});

  @override
  State<_QuizPlayScreen> createState() => _QuizPlayScreenState();
}

class _QuizPlayScreenState extends State<_QuizPlayScreen> {
  final Map<int, int> _selectedAnswers = {};
  final DateTime _startedAt = DateTime.now();
  int _idx = 0;
  bool _submitting = false;

  Future<void> _submit() async {
    setState(() => _submitting = true);
    final elapsed = DateTime.now().difference(_startedAt).inSeconds.clamp(1, 36000);
    final answers = _selectedAnswers.entries
        .map((e) => {'question_id': e.key, 'selected_index': e.value})
        .toList();

    try {
      final res = await widget.api.submitQuizAttempt(
        quizId: (widget.quiz['id'] as num).toInt(),
        answers: answers,
        timeTakenSeconds: elapsed,
      );
      if (!mounted) return;
      final att = (res['attempt'] as Map?) ?? {};
      final hrs = ((att['hours_rewarded'] as num?) ?? 0).toDouble();
      final acc = ((att['accuracy_percentage'] as num?) ?? 0).toDouble();
      final xp = (att['xp_earned'] as num?)?.toInt() ?? 0;

      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: Text(hrs > 0 ? 'Target Achieved!' : 'Quiz Completed'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Accuracy: ${acc.toStringAsFixed(0)}% (${att['correct_count']}/${att['total_questions']})'),
              Text('XP Earned: +$xp XP'),
              const SizedBox(height: 8),
              if (hrs > 0)
                Text(
                  'Unlocked +${hrs.toStringAsFixed(1)} Free Watching Hours!',
                  style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green),
                )
              else
                Text('Score ${att['target_score_pct'] ?? 100}% to unlock Free Watching Hours.'),
            ],
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Done'),
            ),
          ],
        ),
      );
      await widget.onCompleted();
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to submit quiz. Check your connection.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final questions = ((widget.quiz['questions'] as List?) ?? []).cast<Map<String, dynamic>>();
    if (questions.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.quiz['title']?.toString() ?? 'Quiz')),
        body: const Center(child: Text('This quiz has no questions.')),
      );
    }
    final qn = questions[_idx];
    final qid = (qn['id'] as num).toInt();
    final options = ((qn['options'] as List?) ?? []).map((e) => e.toString()).toList();
    final selected = _selectedAnswers[qid];
    final isLast = _idx == questions.length - 1;

    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.quiz['title']} (${_idx + 1}/${questions.length})'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LinearProgressIndicator(value: (_idx + 1) / questions.length),
            const SizedBox(height: 20),
            Text(qn['question_text']?.toString() ?? '', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 20),
            ...List.generate(options.length, (i) {
              final isChosen = selected == i;
              return Card(
                color: isChosen ? Theme.of(context).colorScheme.primaryContainer : null,
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: CircleAvatar(child: Text(String.fromCharCode(65 + i))),
                  title: Text(options[i]),
                  onTap: () => setState(() => _selectedAnswers[qid] = i),
                ),
              );
            }),
            const Spacer(),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: selected == null || _submitting
                    ? null
                    : () {
                        if (isLast) {
                          _submit();
                        } else {
                          setState(() => _idx++);
                        }
                      },
                child: _submitting
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(isLast ? 'Submit Quiz' : 'Next Question'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
