import React, { useEffect, useMemo, useState } from 'react'
import { api } from '@/lib/api'
import {
  Gamepad2, BrainCircuit, Trophy, Star, BarChart3, Search, Flame,
  Plus, Trash2, Eye, EyeOff, Edit3, Gift, CheckCircle2, AlertTriangle, Loader2, X, Award
} from 'lucide-react'

const QUIZ_TYPES = ['TRIVIA', 'CHARACTER', 'ACTOR', 'SCENE', 'QUOTE', 'SOUNDTRACK', 'DIRECTOR', 'TRUE_FALSE']
const DIFFICULTIES = ['EASY', 'MEDIUM', 'HARD', 'EXPERT']

export default function GamificationCMS() {
  const [activeTab, setActiveTab] = useState<'quizzes' | 'economy' | 'leaderboards' | 'challenges' | 'analytics'>('quizzes')
  const [overview, setOverview] = useState<any | null>(null)
  const [loading, setLoading] = useState(true)
  const [search, setSearch] = useState('')
  const [msg, setMsg] = useState<{ text: string; type: 'success' | 'error' } | null>(null)

  // Modals
  const [showAiModal, setShowAiModal] = useState(false)
  const [aiForm, setAiForm] = useState({
    movie_title: '',
    quiz_type: 'TRIVIA',
    difficulty: 'MEDIUM',
    question_count: 5,
    target_score_pct: 100,
    free_watch_hours_reward: 2.0,
  })
  const [isGenerating, setIsGenerating] = useState(false)

  const [showManualModal, setShowManualModal] = useState(false)
  const [editingQuizId, setEditingQuizId] = useState<number | null>(null)
  const [quizForm, setQuizForm] = useState<any>({
    title: '',
    movie_title: '',
    quiz_type: 'TRIVIA',
    difficulty: 'MEDIUM',
    target_score_pct: 100,
    free_watch_hours_reward: 2.0,
    questions: [
      { question_text: '', options: ['', '', '', ''], correct_index: 0, explanation: '', points: 20, time_limit_seconds: 20 },
    ],
  })

  // Economy state
  const [economyForm, setEconomyForm] = useState<any>({})
  const [savingEconomy, setSavingEconomy] = useState(false)

  // Challenge & Badge modals
  const [challengeForm, setChallengeForm] = useState({ title: '', description: '', target_count: 1, xp_reward: 100, free_hours_reward: 1.0 })
  const [badgeForm, setBadgeForm] = useState({ name: '', description: '', rarity: 'RARE', criteria: 'xp_threshold', required_xp: 500 })

  const notify = (text: string, type: 'success' | 'error' = 'success') => {
    setMsg({ text, type })
    setTimeout(() => setMsg(null), 4500)
  }

  const loadOverview = async () => {
    setLoading(true)
    try {
      const res = await api.get('/gamification/admin/overview')
      setOverview(res.data)
      setEconomyForm(res.data?.economy || {})
    } catch {
      notify('Failed to load gamification overview', 'error')
    } finally {
      setLoading(false)
    }
  }

  useEffect(() => {
    loadOverview()
  }, [])

  const filteredQuizzes = useMemo(() => {
    const list = overview?.quizzes || []
    const q = search.trim().toLowerCase()
    if (!q) return list
    return list.filter((item: any) =>
      (item.title || '').toLowerCase().includes(q) ||
      (item.movie_title || '').toLowerCase().includes(q) ||
      (item.quiz_type || '').toLowerCase().includes(q)
    )
  }, [overview, search])

  const handleGenerateAi = async (e: React.FormEvent) => {
    e.preventDefault()
    if (!aiForm.movie_title.trim()) return
    setIsGenerating(true)
    try {
      const res = await api.post('/gamification/admin/quizzes/generate-ai', aiForm)
      const created = res.data?.quiz
      setShowAiModal(false)
      setAiForm({ ...aiForm, movie_title: '' })
      notify(`Generated "${created.title}" (${created.questions?.length || 0} questions) as Draft. Review & Publish when ready!`)
      await loadOverview()
      if (created) {
        openEditQuiz(created)
      }
    } catch (err: any) {
      notify(err?.response?.data?.error || err?.response?.data?.detail || 'AI generation failed', 'error')
    } finally {
      setIsGenerating(false)
    }
  }

  const openCreateManual = () => {
    setEditingQuizId(null)
    setQuizForm({
      title: '',
      movie_title: '',
      quiz_type: 'TRIVIA',
      difficulty: 'MEDIUM',
      target_score_pct: economyForm?.default_target_score_pct ?? 100,
      free_watch_hours_reward: economyForm?.default_free_watch_hours_reward ?? 2.0,
      questions: [
        { question_text: '', options: ['', '', '', ''], correct_index: 0, explanation: '', points: 20, time_limit_seconds: 20 },
      ],
    })
    setShowManualModal(true)
  }

  const openEditQuiz = (q: any) => {
    setEditingQuizId(q.id)
    setQuizForm({
      title: q.title,
      movie_title: q.movie_title || '',
      quiz_type: q.quiz_type || 'TRIVIA',
      difficulty: q.difficulty || 'MEDIUM',
      target_score_pct: q.target_score_pct ?? 100,
      free_watch_hours_reward: q.free_watch_hours_reward ?? 2.0,
      questions: (q.questions || []).map((qn: any) => ({
        id: qn.id,
        question_text: qn.question_text,
        options: [...(qn.options || ['', '', '', '']), '', '', '', ''].slice(0, 4),
        correct_index: qn.correct_index ?? 0,
        explanation: qn.explanation || '',
        points: qn.points ?? 20,
        time_limit_seconds: qn.time_limit_seconds ?? 20,
      })),
    })
    setShowManualModal(true)
  }

  const handleSaveManualQuiz = async (e: React.FormEvent) => {
    e.preventDefault()
    try {
      const cleanQuestions = quizForm.questions.map((qn: any) => ({
        ...qn,
        options: qn.options.map((o: string) => o.trim()).filter(Boolean),
        correct_index: Number(qn.correct_index),
        points: Number(qn.points) || 20,
      }))
      const payload = { ...quizForm, questions: cleanQuestions }
      if (editingQuizId) {
        await api.patch(`/gamification/admin/quizzes/${editingQuizId}`, payload)
        notify('Quiz updated')
      } else {
        await api.post('/gamification/admin/quizzes', payload)
        notify('Manual quiz created as Draft')
      }
      setShowManualModal(false)
      await loadOverview()
    } catch (err: any) {
      notify(err?.response?.data?.error || err?.response?.data?.detail || 'Failed to save quiz', 'error')
    }
  }

  const handleTogglePublish = async (q: any) => {
    try {
      await api.post(`/gamification/admin/quizzes/${q.id}/publish`, { publish: !q.is_published })
      notify(
        !q.is_published
          ? `Published "${q.title}" & sent Free Watching Hours target notification!`
          : `Unpublished "${q.title}"`
      )
      await loadOverview()
    } catch (err: any) {
      notify(err?.response?.data?.error || err?.response?.data?.detail || 'Failed to toggle publish status', 'error')
    }
  }

  const handleDeleteQuiz = async (q: any) => {
    try {
      await api.delete(`/gamification/admin/quizzes/${q.id}`)
      notify(`Deleted "${q.title}"`)
      await loadOverview()
    } catch {
      notify('Failed to delete quiz', 'error')
    }
  }

  const handleSaveEconomy = async (e: React.FormEvent) => {
    e.preventDefault()
    setSavingEconomy(true)
    try {
      await api.put('/gamification/admin/economy', economyForm)
      notify('XP & Free Watching Hours economy updated')
      await loadOverview()
    } catch {
      notify('Failed to save economy rules', 'error')
    } finally {
      setSavingEconomy(false)
    }
  }

  const handleCreateChallenge = async (e: React.FormEvent) => {
    e.preventDefault()
    try {
      await api.post('/gamification/admin/challenges', challengeForm)
      setChallengeForm({ title: '', description: '', target_count: 1, xp_reward: 100, free_hours_reward: 1.0 })
      notify('Daily challenge created & users notified')
      await loadOverview()
    } catch {
      notify('Failed to create challenge', 'error')
    }
  }

  const handleCreateBadge = async (e: React.FormEvent) => {
    e.preventDefault()
    try {
      await api.post('/gamification/admin/badges', badgeForm)
      setBadgeForm({ name: '', description: '', rarity: 'RARE', criteria: 'xp_threshold', required_xp: 500 })
      notify('Badge created')
      await loadOverview()
    } catch {
      notify('Failed to create badge', 'error')
    }
  }

  const kpis = overview?.kpis || {}

  return (
    <div className="space-y-6">
      {/* Header */}
      <div className="flex flex-wrap justify-between items-center gap-4">
        <div>
          <h1 className="text-2xl md:text-3xl font-bold text-zinc-900 dark:text-white tracking-tight flex items-center gap-3">
            <Gamepad2 className="text-blue-500 w-7 h-7" />
            Gamification, AI Quizzes & Free Watch Rewards
          </h1>
          <p className="text-zinc-500 dark:text-zinc-400 mt-1 text-sm">
            Author manual or Gemini AI quizzes, set score targets that grant Free Watching Hours, notify users, and monitor real leaderboards.
          </p>
        </div>
        <div className="flex items-center gap-2.5">
          <button
            onClick={openCreateManual}
            className="px-4 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 text-sm font-medium text-zinc-800 dark:text-zinc-200 hover:bg-zinc-50 dark:hover:bg-surface-800 flex items-center gap-1.5"
          >
            <Plus className="w-4 h-4" /> Create Manual Quiz
          </button>
          <button
            onClick={() => setShowAiModal(true)}
            className="btn-primary flex items-center gap-2"
          >
            <BrainCircuit className="w-4 h-4" />
            <span>Generate AI Quiz</span>
          </button>
        </div>
      </div>

      {msg && (
        <div className={`p-3 rounded-xl text-sm flex items-center gap-2 border ${
          msg.type === 'success'
            ? 'bg-emerald-500/10 border-emerald-500/30 text-emerald-400'
            : 'bg-red-500/10 border-red-500/30 text-red-400'
        }`}>
          {msg.type === 'success' ? <CheckCircle2 size={16} /> : <AlertTriangle size={16} />}
          <span>{msg.text}</span>
        </div>
      )}

      {/* Top Real KPIs */}
      <div className="grid grid-cols-2 lg:grid-cols-4 gap-4">
        <div className="p-4 rounded-xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800">
          <div className="text-xs text-zinc-500">Published / Total Quizzes</div>
          <div className="text-2xl font-bold text-zinc-900 dark:text-white mt-1">
            {kpis.published_quizzes ?? 0} <span className="text-sm font-normal text-zinc-500">/ {kpis.total_quizzes ?? 0}</span>
          </div>
        </div>
        <div className="p-4 rounded-xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800">
          <div className="text-xs text-zinc-500">Total Quiz Attempts</div>
          <div className="text-2xl font-bold text-zinc-900 dark:text-white mt-1">{kpis.total_attempts ?? 0}</div>
        </div>
        <div className="p-4 rounded-xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800">
          <div className="text-xs text-zinc-500">Average Score Accuracy</div>
          <div className="text-2xl font-bold text-blue-500 mt-1">{kpis.avg_accuracy_pct ?? 0}%</div>
        </div>
        <div className="p-4 rounded-xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800">
          <div className="text-xs text-zinc-500">Free Watch Hours Granted</div>
          <div className="text-2xl font-bold text-emerald-500 mt-1 flex items-center gap-1.5">
            <Gift size={20} /> {kpis.total_free_hours_granted ?? 0}h
          </div>
        </div>
      </div>

      {/* Tabs */}
      <div className="flex space-x-1 bg-zinc-100 dark:bg-surface-900/50 p-1 rounded-xl border border-zinc-200 dark:border-surface-800/50 overflow-x-auto">
        {[
          { id: 'quizzes', icon: BrainCircuit, label: 'Quiz Engine' },
          { id: 'economy', icon: Flame, label: 'XP & Free Watch Economy' },
          { id: 'leaderboards', icon: Trophy, label: 'Leaderboards' },
          { id: 'challenges', icon: Star, label: 'Challenges & Badges' },
          { id: 'analytics', icon: BarChart3, label: 'Quiz Analytics' },
        ].map((tab: any) => (
          <button
            key={tab.id}
            onClick={() => setActiveTab(tab.id)}
            className={`flex-1 flex items-center justify-center space-x-2 py-2 px-3 rounded-lg text-sm font-medium transition-all whitespace-nowrap ${
              activeTab === tab.id
                ? 'bg-white dark:bg-surface-800 text-zinc-900 dark:text-white shadow-sm font-semibold'
                : 'text-zinc-600 dark:text-surface-400 hover:text-zinc-900 dark:hover:text-white hover:bg-zinc-200/50 dark:hover:bg-surface-800/50'
            }`}
          >
            <tab.icon className="w-4 h-4" />
            <span>{tab.label}</span>
          </button>
        ))}
      </div>

      {/* Main Content */}
      <div className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-xl overflow-hidden shadow-sm min-h-[420px]">
        {loading ? (
          <div className="py-20 text-center text-zinc-400"><Loader2 className="animate-spin mx-auto" /></div>
        ) : (
          <>
            {/* QUIZ ENGINE */}
            {activeTab === 'quizzes' && (
              <div>
                <div className="p-4 border-b border-zinc-200 dark:border-surface-800 flex flex-wrap justify-between items-center gap-3 bg-zinc-50/50 dark:bg-surface-900/50">
                  <div className="relative w-72">
                    <Search className="w-4 h-4 absolute left-3 top-1/2 -translate-y-1/2 text-zinc-400" />
                    <input
                      type="text"
                      value={search}
                      onChange={(e) => setSearch(e.target.value)}
                      placeholder="Search quizzes or movies..."
                      className="input-field pl-9 py-1.5 w-full"
                    />
                  </div>
                  <span className="text-xs text-zinc-500">Publishing a quiz automatically notifies users of its Free Watching Hours target.</span>
                </div>

                {filteredQuizzes.length === 0 ? (
                  <div className="py-16 text-center text-sm text-zinc-500">
                    No quizzes created yet. Click <strong>Create Manual Quiz</strong> or <strong>Generate AI Quiz</strong> to create your first quiz.
                  </div>
                ) : (
                  <div className="overflow-x-auto">
                    <table className="data-table">
                      <thead>
                        <tr>
                          <th>Quiz & Movie/Series Target</th>
                          <th>Type & Difficulty</th>
                          <th>Questions</th>
                          <th>Free Watch Reward Target</th>
                          <th>Status</th>
                          <th className="text-right">Actions</th>
                        </tr>
                      </thead>
                      <tbody>
                        {filteredQuizzes.map((q: any) => (
                          <tr key={q.id}>
                            <td>
                              <div className="font-semibold text-zinc-900 dark:text-white">{q.title}</div>
                              <div className="text-xs text-zinc-500">{q.movie_title} {q.is_ai_generated ? '• Gemini AI' : '• Manual'}</div>
                            </td>
                            <td>
                              <span className="text-xs font-medium">{q.quiz_type} • {q.difficulty}</span>
                            </td>
                            <td className="font-semibold">{q.question_count ?? q.questions?.length ?? 0}</td>
                            <td>
                              <span className="inline-flex items-center gap-1 px-2.5 py-0.5 rounded-full text-xs font-semibold bg-emerald-500/15 text-emerald-400">
                                <Gift size={12} /> {q.free_watch_hours_reward}h @ {q.target_score_pct}%+
                              </span>
                            </td>
                            <td>
                              <span className={`px-2 py-0.5 rounded-full text-xs font-semibold ${
                                q.is_published
                                  ? 'bg-emerald-500/15 text-emerald-400'
                                  : 'bg-amber-500/15 text-amber-400'
                              }`}>
                                {q.is_published ? 'Published' : 'Draft'}
                              </span>
                            </td>
                            <td>
                              <div className="flex items-center justify-end gap-1.5">
                                <button
                                  onClick={() => openEditQuiz(q)}
                                  className="btn-ghost text-xs py-1 px-2 border border-zinc-200 dark:border-surface-700"
                                >
                                  <Edit3 size={12} className="mr-1" /> Edit Questions
                                </button>
                                <button
                                  onClick={() => handleTogglePublish(q)}
                                  className={`px-2.5 py-1 rounded-lg text-xs font-semibold inline-flex items-center gap-1 ${
                                    q.is_published ? 'bg-zinc-200 dark:bg-surface-800 text-zinc-700 dark:text-zinc-200' : 'bg-blue-600 text-white'
                                  }`}
                                >
                                  {q.is_published ? <EyeOff size={12} /> : <Eye size={12} />}
                                  {q.is_published ? 'Unpublish' : 'Publish & Notify'}
                                </button>
                                <button
                                  onClick={() => handleDeleteQuiz(q)}
                                  className="p-1.5 rounded-lg text-red-500 hover:bg-red-500/10"
                                  title="Delete quiz"
                                >
                                  <Trash2 size={14} />
                                </button>
                              </div>
                            </td>
                          </tr>
                        ))}
                      </tbody>
                    </table>
                  </div>
                )}
              </div>
            )}

            {/* ECONOMY TAB */}
            {activeTab === 'economy' && (
              <form onSubmit={handleSaveEconomy} className="p-6 max-w-3xl space-y-5">
                <div>
                  <h3 className="text-lg font-bold text-zinc-900 dark:text-white">XP, Streak & Free Watching Hours Economy</h3>
                  <p className="text-xs text-zinc-500">Configure how XP, streak bonuses, and target Free Watching Hours are calculated across the platform.</p>
                </div>
                <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
                  {[
                    ['xp_per_correct_answer', 'XP per Correct Answer'],
                    ['max_score_bonus_xp', 'Max Score Bonus XP'],
                    ['daily_streak_bonus_xp', 'Daily Streak Check-In Bonus XP'],
                    ['watch_activity_xp', 'Watch Activity XP'],
                    ['default_target_score_pct', 'Default Target Score % (for Free Hours)'],
                    ['default_free_watch_hours_reward', 'Default Free Watching Hours Granted'],
                    ['free_watch_expiry_days', 'Free Watch Hours Validity (Days)'],
                    ['quiz_reward_cooldown_hours', 'Anti-Cheat Reward Cooldown (Hours)'],
                  ].map(([key, label]) => (
                    <div key={key}>
                      <label className="block text-xs text-zinc-500 mb-1">{label}</label>
                      <input
                        type="number"
                        step="any"
                        value={economyForm[key] ?? ''}
                        onChange={(e) => setEconomyForm({ ...economyForm, [key]: Number(e.target.value) })}
                        className="input-field w-full"
                      />
                    </div>
                  ))}
                </div>
                <button type="submit" disabled={savingEconomy} className="btn-primary">
                  {savingEconomy ? 'Saving...' : 'Save Economy Rules'}
                </button>
              </form>
            )}

            {/* LEADERBOARDS TAB */}
            {activeTab === 'leaderboards' && (
              <div className="p-6">
                <h3 className="text-lg font-bold text-zinc-900 dark:text-white mb-4">Live Global Leaderboard</h3>
                {(overview?.leaderboard || []).length === 0 ? (
                  <div className="py-14 text-center text-sm text-zinc-500">No real user XP recorded yet. Scores appear automatically when users complete quizzes or check-ins.</div>
                ) : (
                  <table className="data-table">
                    <thead>
                      <tr>
                        <th>Rank</th>
                        <th>Player</th>
                        <th>Level</th>
                        <th>Total XP</th>
                        <th>Streak</th>
                        <th>Quizzes</th>
                        <th>Free Hours Earned</th>
                      </tr>
                    </thead>
                    <tbody>
                      {overview.leaderboard.map((r: any) => (
                        <tr key={r.user_id}>
                          <td className="font-bold">#{r.rank}</td>
                          <td className="font-semibold">{r.display_name}</td>
                          <td>L{r.level} • {r.level_title}</td>
                          <td className="font-bold text-blue-500">{r.total_xp.toLocaleString()} XP</td>
                          <td>{r.current_streak}d</td>
                          <td>{r.quizzes_completed}</td>
                          <td className="text-emerald-500 font-semibold">{r.free_watch_hours_balance}h</td>
                        </tr>
                      ))}
                    </tbody>
                  </table>
                )}
              </div>
            )}

            {/* CHALLENGES & BADGES TAB */}
            {activeTab === 'challenges' && (
              <div className="p-6 grid grid-cols-1 lg:grid-cols-2 gap-6">
                <div className="space-y-4">
                  <h3 className="text-base font-bold text-zinc-900 dark:text-white flex items-center gap-2">
                    <Star size={16} className="text-amber-500" /> Daily Challenges
                  </h3>
                  <form onSubmit={handleCreateChallenge} className="p-4 rounded-xl border border-zinc-200 dark:border-surface-800 space-y-3">
                    <input
                      required
                      placeholder="Challenge Title (e.g. Score 100% on any Sci-Fi Quiz)"
                      value={challengeForm.title}
                      onChange={(e) => setChallengeForm({ ...challengeForm, title: e.target.value })}
                      className="input-field w-full"
                    />
                    <div className="grid grid-cols-2 gap-3">
                      <input
                        type="number"
                        placeholder="XP Reward"
                        value={challengeForm.xp_reward}
                        onChange={(e) => setChallengeForm({ ...challengeForm, xp_reward: Number(e.target.value) })}
                        className="input-field"
                      />
                      <input
                        type="number"
                        step="0.5"
                        placeholder="Free Watch Hours"
                        value={challengeForm.free_hours_reward}
                        onChange={(e) => setChallengeForm({ ...challengeForm, free_hours_reward: Number(e.target.value) })}
                        className="input-field"
                      />
                    </div>
                    <button type="submit" className="btn-primary text-xs">Add Daily Challenge & Notify</button>
                  </form>
                  <div className="space-y-2">
                    {(overview?.challenges || []).map((c: any) => (
                      <div key={c.id} className="p-3 rounded-xl border border-zinc-200 dark:border-surface-800 flex justify-between items-center text-xs">
                        <div>
                          <div className="font-semibold">{c.title}</div>
                          <div className="text-zinc-500">Active: {c.active_date}</div>
                        </div>
                        <span className="font-semibold text-emerald-500">+{c.xp_reward} XP {c.free_hours_reward > 0 ? `• ${c.free_hours_reward}h Free` : ''}</span>
                      </div>
                    ))}
                  </div>
                </div>

                <div className="space-y-4">
                  <h3 className="text-base font-bold text-zinc-900 dark:text-white flex items-center gap-2">
                    <Award size={16} className="text-purple-500" /> Unlockable Badges
                  </h3>
                  <form onSubmit={handleCreateBadge} className="p-4 rounded-xl border border-zinc-200 dark:border-surface-800 space-y-3">
                    <input
                      required
                      placeholder="Badge Name"
                      value={badgeForm.name}
                      onChange={(e) => setBadgeForm({ ...badgeForm, name: e.target.value })}
                      className="input-field w-full"
                    />
                    <input
                      placeholder="Description"
                      value={badgeForm.description}
                      onChange={(e) => setBadgeForm({ ...badgeForm, description: e.target.value })}
                      className="input-field w-full"
                    />
                    <div className="grid grid-cols-2 gap-3">
                      <select
                        value={badgeForm.rarity}
                        onChange={(e) => setBadgeForm({ ...badgeForm, rarity: e.target.value })}
                        className="input-field"
                      >
                        <option value="COMMON">COMMON</option>
                        <option value="RARE">RARE</option>
                        <option value="EPIC">EPIC</option>
                        <option value="LEGENDARY">LEGENDARY</option>
                      </select>
                      <input
                        type="number"
                        placeholder="Required XP"
                        value={badgeForm.required_xp}
                        onChange={(e) => setBadgeForm({ ...badgeForm, required_xp: Number(e.target.value) })}
                        className="input-field"
                      />
                    </div>
                    <button type="submit" className="btn-primary text-xs">Add Badge</button>
                  </form>
                  <div className="space-y-2">
                    {(overview?.badges || []).map((b: any) => (
                      <div key={b.id} className="p-3 rounded-xl border border-zinc-200 dark:border-surface-800 flex justify-between items-center text-xs">
                        <div>
                          <div className="font-semibold">{b.name}</div>
                          <div className="text-zinc-500">{b.description}</div>
                        </div>
                        <span className="px-2 py-0.5 rounded bg-purple-500/15 text-purple-400 font-semibold">{b.rarity}</span>
                      </div>
                    ))}
                  </div>
                </div>
              </div>
            )}

            {/* ANALYTICS TAB */}
            {activeTab === 'analytics' && (
              <div className="p-6 space-y-6">
                <h3 className="text-base font-bold text-zinc-900 dark:text-white">Per-Quiz Engagement & Free Hours Unlocked</h3>
                <table className="data-table">
                  <thead>
                    <tr>
                      <th>Quiz</th>
                      <th>Attempts</th>
                      <th>Avg Accuracy</th>
                      <th>Target %</th>
                      <th>Free Watch Hours Unlocked</th>
                    </tr>
                  </thead>
                  <tbody>
                    {(overview?.quiz_analytics || []).map((qa: any) => (
                      <tr key={qa.quiz_id}>
                        <td className="font-semibold">{qa.title}</td>
                        <td>{qa.attempts}</td>
                        <td>{qa.avg_accuracy_pct}%</td>
                        <td>{qa.target_score_pct}%</td>
                        <td className="text-emerald-500 font-semibold">{qa.free_hours_unlocked}h</td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            )}
          </>
        )}
      </div>

      {/* Generate AI Quiz Modal */}
      {showAiModal && (
        <div className="fixed inset-0 z-50 bg-black/70 backdrop-blur-sm flex items-center justify-center p-4">
          <form onSubmit={handleGenerateAi} className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-2xl w-full max-w-lg p-6 space-y-4 shadow-2xl">
            <div className="flex items-center justify-between">
              <h3 className="text-lg font-bold text-zinc-900 dark:text-white flex items-center gap-2">
                <BrainCircuit className="text-blue-500" size={18} /> Generate AI Movie/Series Quiz
              </h3>
              <button type="button" onClick={() => setShowAiModal(false)}><X size={18} /></button>
            </div>
            <div>
              <label className="block text-xs text-zinc-500 mb-1">Movie or TV Series Title</label>
              <input
                required
                placeholder="e.g. Breaking Bad or Inception"
                value={aiForm.movie_title}
                onChange={(e) => setAiForm({ ...aiForm, movie_title: e.target.value })}
                className="input-field w-full"
              />
            </div>
            <div className="grid grid-cols-2 gap-3">
              <div>
                <label className="block text-xs text-zinc-500 mb-1">Quiz Type</label>
                <select value={aiForm.quiz_type} onChange={(e) => setAiForm({ ...aiForm, quiz_type: e.target.value })} className="input-field w-full">
                  {QUIZ_TYPES.map((t) => <option key={t} value={t}>{t}</option>)}
                </select>
              </div>
              <div>
                <label className="block text-xs text-zinc-500 mb-1">Difficulty</label>
                <select value={aiForm.difficulty} onChange={(e) => setAiForm({ ...aiForm, difficulty: e.target.value })} className="input-field w-full">
                  {DIFFICULTIES.map((d) => <option key={d} value={d}>{d}</option>)}
                </select>
              </div>
              <div>
                <label className="block text-xs text-zinc-500 mb-1">Questions Count</label>
                <input type="number" min={1} max={15} value={aiForm.question_count} onChange={(e) => setAiForm({ ...aiForm, question_count: Number(e.target.value) })} className="input-field w-full" />
              </div>
              <div>
                <label className="block text-xs text-zinc-500 mb-1">Target Score % for Reward</label>
                <input type="number" min={1} max={100} value={aiForm.target_score_pct} onChange={(e) => setAiForm({ ...aiForm, target_score_pct: Number(e.target.value) })} className="input-field w-full" />
              </div>
            </div>
            <div>
              <label className="block text-xs text-zinc-500 mb-1">Free Watching Hours Reward (when target met)</label>
              <input type="number" step="0.5" min={0} value={aiForm.free_watch_hours_reward} onChange={(e) => setAiForm({ ...aiForm, free_watch_hours_reward: Number(e.target.value) })} className="input-field w-full" />
            </div>
            <div className="flex justify-end gap-2 pt-2">
              <button type="button" onClick={() => setShowAiModal(false)} className="btn-ghost">Cancel</button>
              <button type="submit" disabled={isGenerating} className="btn-primary flex items-center gap-2">
                {isGenerating && <Loader2 size={14} className="animate-spin" />}
                Generate Draft Quiz
              </button>
            </div>
          </form>
        </div>
      )}

      {/* Create / Edit Manual Quiz Modal */}
      {showManualModal && (
        <div className="fixed inset-0 z-50 bg-black/75 backdrop-blur-sm flex items-center justify-center p-4">
          <form onSubmit={handleSaveManualQuiz} className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-2xl w-full max-w-3xl max-h-[90vh] flex flex-col overflow-hidden shadow-2xl">
            <div className="px-6 py-4 border-b border-zinc-200 dark:border-surface-800 flex items-center justify-between">
              <h3 className="text-lg font-bold text-zinc-900 dark:text-white">
                {editingQuizId ? 'Review & Edit Quiz Questions' : 'Create Manual Quiz'}
              </h3>
              <button type="button" onClick={() => setShowManualModal(false)}><X size={18} /></button>
            </div>
            <div className="flex-1 overflow-y-auto p-6 space-y-4">
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                <div>
                  <label className="block text-xs text-zinc-500 mb-1">Quiz Title</label>
                  <input required value={quizForm.title} onChange={(e) => setQuizForm({ ...quizForm, title: e.target.value })} className="input-field w-full" />
                </div>
                <div>
                  <label className="block text-xs text-zinc-500 mb-1">Movie / Series Target</label>
                  <input required value={quizForm.movie_title} onChange={(e) => setQuizForm({ ...quizForm, movie_title: e.target.value })} className="input-field w-full" />
                </div>
                <div>
                  <label className="block text-xs text-zinc-500 mb-1">Target Score % (to win Free Hours)</label>
                  <input type="number" min={1} max={100} value={quizForm.target_score_pct} onChange={(e) => setQuizForm({ ...quizForm, target_score_pct: Number(e.target.value) })} className="input-field w-full" />
                </div>
                <div>
                  <label className="block text-xs text-zinc-500 mb-1">Free Watching Hours Reward</label>
                  <input type="number" step="0.5" min={0} value={quizForm.free_watch_hours_reward} onChange={(e) => setQuizForm({ ...quizForm, free_watch_hours_reward: Number(e.target.value) })} className="input-field w-full" />
                </div>
              </div>

              <div className="space-y-3 pt-2">
                <div className="flex items-center justify-between">
                  <span className="text-xs font-bold uppercase text-zinc-500">Questions ({quizForm.questions.length})</span>
                  <button
                    type="button"
                    onClick={() => setQuizForm({
                      ...quizForm,
                      questions: [
                        ...quizForm.questions,
                        { question_text: '', options: ['', '', '', ''], correct_index: 0, explanation: '', points: 20, time_limit_seconds: 20 },
                      ],
                    })}
                    className="text-xs font-semibold text-blue-500 flex items-center gap-1"
                  >
                    <Plus size={14} /> Add Question
                  </button>
                </div>

                {quizForm.questions.map((qn: any, idx: number) => (
                  <div key={idx} className="p-4 rounded-xl border border-zinc-200 dark:border-surface-800 space-y-2.5">
                    <div className="flex items-center justify-between gap-2">
                      <span className="text-xs font-bold text-zinc-400">Question {idx + 1}</span>
                      {quizForm.questions.length > 1 && (
                        <button
                          type="button"
                          onClick={() => setQuizForm({ ...quizForm, questions: quizForm.questions.filter((_: any, i: number) => i !== idx) })}
                          className="text-red-500 text-xs"
                        >
                          Remove
                        </button>
                      )}
                    </div>
                    <input
                      required
                      placeholder="Question text..."
                      value={qn.question_text}
                      onChange={(e) => {
                        const next = [...quizForm.questions]
                        next[idx] = { ...qn, question_text: e.target.value }
                        setQuizForm({ ...quizForm, questions: next })
                      }}
                      className="input-field w-full"
                    />
                    <div className="grid grid-cols-1 sm:grid-cols-2 gap-2">
                      {qn.options.map((opt: string, optIdx: number) => (
                        <div key={optIdx} className="flex items-center gap-2">
                          <input
                            type="radio"
                            name={`correct-${idx}`}
                            checked={Number(qn.correct_index) === optIdx}
                            onChange={() => {
                              const next = [...quizForm.questions]
                              next[idx] = { ...qn, correct_index: optIdx }
                              setQuizForm({ ...quizForm, questions: next })
                            }}
                          />
                          <input
                            required={optIdx < 2}
                            placeholder={`Option ${optIdx + 1}`}
                            value={opt}
                            onChange={(e) => {
                              const nextOpts = [...qn.options]
                              nextOpts[optIdx] = e.target.value
                              const next = [...quizForm.questions]
                              next[idx] = { ...qn, options: nextOpts }
                              setQuizForm({ ...quizForm, questions: next })
                            }}
                            className="input-field flex-1 text-xs"
                          />
                        </div>
                      ))}
                    </div>
                    <input
                      placeholder="Explanation shown after answering (optional)"
                      value={qn.explanation || ''}
                      onChange={(e) => {
                        const next = [...quizForm.questions]
                        next[idx] = { ...qn, explanation: e.target.value }
                        setQuizForm({ ...quizForm, questions: next })
                      }}
                      className="input-field w-full text-xs"
                    />
                  </div>
                ))}
              </div>
            </div>
            <div className="px-6 py-4 border-t border-zinc-200 dark:border-surface-800 flex justify-end gap-2">
              <button type="button" onClick={() => setShowManualModal(false)} className="btn-ghost">Cancel</button>
              <button type="submit" className="btn-primary">Save Quiz</button>
            </div>
          </form>
        </div>
      )}
    </div>
  )
}
