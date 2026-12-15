import { useCallback, useEffect, useState } from 'react'
import {
  Activity, Heart, Bookmark, MessageSquare, Star, PlayCircle, Flag,
  RefreshCw, TrendingUp, Loader2, Users, DollarSign, Crown, Download,
  AlertTriangle, Globe, Film, Tv, Clock, UserCheck, UserMinus
} from 'lucide-react'
import {
  ResponsiveContainer, BarChart, Bar, XAxis, YAxis, Tooltip, CartesianGrid
} from 'recharts'
import { api } from '../lib/api'

interface ExecutiveSummary {
  kpis: {
    total_registered_users: number
    daily_active_users: number
    monthly_active_users: number
    total_subscribers: number
    total_revenue_ugx: number
    total_revenue_usd: number
    avg_watching_hours: number
    retention_7d_pct: number
    subscription_cancellations_total: number
    subscription_cancellations_30d: number
    streaming_failures: number
    downloads_total: number
    downloads_active: number
  }
  most_watched_movies: Array<{ movie_id: number; title: string; views: number; watch_hours: number }>
  most_watched_series: Array<{ series_id: number; title: string; views: number }>
  popular_genres: Array<{ genre: string; count: number }>
  geographic_distribution: Array<{ country: string; users: number }>
  highest_engagement_content: Array<{
    movie_id: number; title: string; favorites: number; watchlist_adds: number
    comments: number; ratings_count: number; plays: number; engagement_score: number
  }>
}

interface Metric { value: number; available: boolean }
interface DashboardData {
  favorites: { total: Metric; last_7_days: Metric }
  watchlist: { total: Metric; last_7_days: Metric }
  comments: { total: Metric; flagged: Metric; pending: Metric; last_7_days: Metric }
  ratings: { total: Metric; average: number | null }
  playback: {
    users_with_progress: Metric
    total_watch_seconds: Metric
    validated_watch_seconds?: Metric
    playback_starts?: Metric
    playback_completions?: Metric
    active_last_7_days: Metric
  }
  events?: { total_events: Metric; detail_opens: Metric }
  reports_pending: Metric
}
interface ContentRow {
  movie_id: number; title: string; favorites: number; watchlist_adds: number
  comments: number; ratings_count: number; avg_rating: number | null; playback_starts: number
}

const fmt = (m: Metric) => (m.available ? m.value.toLocaleString() : '0')
const hours = (s: number) => `${(s / 3600).toFixed(1)} h`

const ZERO_METRIC: Metric = { value: 0, available: true }
const EMPTY_DASHBOARD: DashboardData = {
  favorites: { total: ZERO_METRIC, last_7_days: ZERO_METRIC },
  watchlist: { total: ZERO_METRIC, last_7_days: ZERO_METRIC },
  comments: { total: ZERO_METRIC, flagged: ZERO_METRIC, pending: ZERO_METRIC, last_7_days: ZERO_METRIC },
  ratings: { total: ZERO_METRIC, average: null },
  playback: {
    users_with_progress: ZERO_METRIC,
    total_watch_seconds: ZERO_METRIC,
    validated_watch_seconds: ZERO_METRIC,
    playback_starts: ZERO_METRIC,
    playback_completions: ZERO_METRIC,
    active_last_7_days: ZERO_METRIC,
  },
  events: { total_events: ZERO_METRIC, detail_opens: ZERO_METRIC },
  reports_pending: ZERO_METRIC,
}

export default function Dashboard() {
  const [data, setData] = useState<DashboardData | null>(null)
  const [exec, setExec] = useState<ExecutiveSummary | null>(null)
  const [rows, setRows] = useState<ContentRow[]>([])
  const [loading, setLoading] = useState(true)
  const [needsSync, setNeedsSync] = useState(false)
  const [updatedAt, setUpdatedAt] = useState<Date | null>(null)

  const load = useCallback(async (silent = false) => {
    if (!silent) setLoading(true)
    try {
      const [d, c, ex] = await Promise.all([
        api.get<DashboardData>('/admin/analytics/dashboard'),
        api.get<{ available: boolean; items: ContentRow[] }>('/admin/analytics/content-performance', { params: { limit: 10 } }),
        api.get<ExecutiveSummary>('/admin/analytics/executive-summary').catch(() => ({ data: null })),
      ])
      setData(d.data)
      setRows(c.data.items ?? [])
      if (ex.data) setExec(ex.data)
      setUpdatedAt(new Date())
      setNeedsSync(false)
    } catch {
      setData(prev => prev ?? EMPTY_DASHBOARD)
      setNeedsSync(true)
    } finally {
      if (!silent) setLoading(false)
    }
  }, [])

  useEffect(() => { load() }, [load])

  useEffect(() => {
    if (!needsSync) return
    const timer = window.setTimeout(() => {
      load(true)
    }, 3000)
    return () => window.clearTimeout(timer)
  }, [needsSync, load])

  const exportCsv = () => {
    if (!data) return
    const lines = [
      'Metric,Value',
      `Favorites total,${data.favorites.total.value}`,
      `Watchlist total,${data.watchlist.total.value}`,
      `Comments total,${data.comments.total.value}`,
      `Ratings total,${data.ratings.total.value}`,
      `Reports pending,${data.reports_pending.value}`,
      '',
      'Title,Favorites,Watchlist,Comments,Ratings,Avg rating,Playback starts',
      ...rows.map(r => `"${r.title.replace(/"/g, '""')}",${r.favorites},${r.watchlist_adds},${r.comments},${r.ratings_count},${r.avg_rating ?? ''},${r.playback_starts}`),
    ]
    const url = URL.createObjectURL(new Blob([lines.join('\n')], { type: 'text/csv' }))
    const a = document.createElement('a')
    a.href = url
    a.download = `engagement_report_${new Date().toISOString().split('T')[0]}.csv`
    a.click()
    URL.revokeObjectURL(url)
  }

  const stats = data ? [
    { label: 'Favorites', value: fmt(data.favorites.total), sub: `+${fmt(data.favorites.last_7_days)} in 7d`, icon: Heart },
    { label: 'Watchlist Adds', value: fmt(data.watchlist.total), sub: `+${fmt(data.watchlist.last_7_days)} in 7d`, icon: Bookmark },
    { label: 'Comments', value: fmt(data.comments.total), sub: `${fmt(data.comments.pending)} pending · ${fmt(data.comments.flagged)} flagged`, icon: MessageSquare },
    { label: 'Ratings', value: fmt(data.ratings.total), sub: data.ratings.average != null ? `avg ${data.ratings.average} / 5` : 'no ratings yet', icon: Star },
    { label: 'Viewers With Progress', value: fmt(data.playback.users_with_progress), sub: `${fmt(data.playback.active_last_7_days)} active in 7d`, icon: PlayCircle },
    {
      label: 'Validated Watch Time',
      value: data.playback.validated_watch_seconds?.available
        ? hours(data.playback.validated_watch_seconds.value)
        : (data.playback.total_watch_seconds.available ? hours(data.playback.total_watch_seconds.value) : '0.0 h'),
      sub: data.playback.playback_starts?.available
        ? `${fmt(data.playback.playback_starts)} starts · ${fmt(data.playback.playback_completions!)} completions`
        : 'sum of saved positions',
      icon: Activity,
    },
    { label: 'Pending Reports', value: fmt(data.reports_pending), sub: 'content reports to review', icon: Flag },
  ] : []

  return (
    <div className="space-y-6 animate-in relative">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-2xl font-bold text-zinc-900 dark:text-white tracking-tight">Platform Overview</h2>
          <p className="text-sm text-zinc-500 dark:text-zinc-400 mt-1">
            Live engagement data from the database{updatedAt ? ` · updated ${updatedAt.toLocaleTimeString()}` : ''}.
          </p>
        </div>
        <div className="flex gap-2">
          <button onClick={() => load()} disabled={loading} className="btn-secondary flex items-center gap-2 disabled:opacity-50 cursor-pointer">
            {loading ? <Loader2 size={16} className="animate-spin" /> : <RefreshCw size={16} />} Refresh
          </button>
          <button onClick={exportCsv} disabled={!data} className="btn-primary flex items-center gap-2 disabled:opacity-50 cursor-pointer">
            <Activity size={16} /> Export Report
          </button>
        </div>
      </div>

      <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-4 gap-6">
        {[
          { label: 'Total Registered Users', value: (exec?.kpis.total_registered_users ?? 0).toLocaleString(), sub: `DAU ${(exec?.kpis.daily_active_users ?? 0).toLocaleString()} · MAU ${(exec?.kpis.monthly_active_users ?? 0).toLocaleString()}`, icon: Users },
          { label: 'Active Subscribers', value: (exec?.kpis.total_subscribers ?? 0).toLocaleString(), sub: `${exec?.kpis.subscription_cancellations_30d ?? 0} cancellations (30d) · ${exec?.kpis.subscription_cancellations_total ?? 0} total`, icon: Crown },
          { label: 'Total Revenue', value: `UGX ${Math.round(exec?.kpis.total_revenue_ugx ?? 0).toLocaleString()}`, sub: `USD $${(exec?.kpis.total_revenue_usd ?? 0).toFixed(2)} completed payments`, icon: DollarSign },
          { label: 'Avg Watching Hours', value: `${(exec?.kpis.avg_watching_hours ?? 0).toFixed(1)} h`, sub: `7-day user retention: ${(exec?.kpis.retention_7d_pct ?? 0).toFixed(1)}%`, icon: Clock },
          { label: 'Downloads', value: (exec?.kpis.downloads_active ?? 0).toLocaleString(), sub: `${(exec?.kpis.downloads_total ?? 0).toLocaleString()} total offline records`, icon: Download },
          { label: 'Streaming Failures', value: (exec?.kpis.streaming_failures ?? 0).toLocaleString(), sub: 'Reported movie & episode playback errors', icon: AlertTriangle },
          { label: '7-Day Retention', value: `${(exec?.kpis.retention_7d_pct ?? 0).toFixed(1)}%`, sub: 'Returning viewers week-over-week', icon: UserCheck },
          { label: 'Cancellations', value: (exec?.kpis.subscription_cancellations_total ?? 0).toLocaleString(), sub: `${exec?.kpis.subscription_cancellations_30d ?? 0} in last 30 days`, icon: UserMinus },
          ...stats,
        ].map((stat) => (
          <div key={stat.label} className="metric-card p-6 flex flex-col justify-between">
            <div className="flex items-center justify-between text-zinc-500 dark:text-surface-400 mb-4">
              <span className="text-xs font-semibold uppercase tracking-wider">{stat.label}</span>
              <div className="p-2 rounded-lg bg-zinc-100 dark:bg-surface-800 border border-zinc-200 dark:border-surface-700/50 text-zinc-800 dark:text-white">
                <stat.icon size={18} />
              </div>
            </div>
            <div className="mt-auto">
              <span className="text-3xl font-bold text-zinc-900 dark:text-white tracking-tight">{stat.value}</span>
              <p className="text-xs text-zinc-500 dark:text-zinc-400 mt-1">{stat.sub}</p>
            </div>
          </div>
        ))}
      </div>

      {/* Charts: Popular Genres & Geographic Distribution */}
      <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
        <div className="glass-card p-6">
          <div className="flex items-center gap-2 text-zinc-900 dark:text-white font-semibold mb-4">
            <Film size={18} className="text-purple-500" />
            <span>Most Popular Genres</span>
          </div>
          {(exec?.popular_genres?.length ?? 0) === 0 ? (
            <p className="text-xs text-zinc-500 py-8 text-center">No genre distribution data yet.</p>
          ) : (
            <div className="h-64 w-full">
              <ResponsiveContainer width="100%" height="100%">
                <BarChart data={exec?.popular_genres || []}>
                  <CartesianGrid strokeDasharray="3 3" stroke="#27272a" />
                  <XAxis dataKey="genre" tick={{ fontSize: 11, fill: '#a1a1aa' }} />
                  <YAxis tick={{ fontSize: 11, fill: '#a1a1aa' }} />
                  <Tooltip />
                  <Bar dataKey="count" fill="#8b5cf6" radius={[6, 6, 0, 0]} />
                </BarChart>
              </ResponsiveContainer>
            </div>
          )}
        </div>

        <div className="glass-card p-6">
          <div className="flex items-center gap-2 text-zinc-900 dark:text-white font-semibold mb-4">
            <Globe size={18} className="text-emerald-500" />
            <span>Geographic Distribution of Users</span>
          </div>
          {(exec?.geographic_distribution?.length ?? 0) === 0 ? (
            <p className="text-xs text-zinc-500 py-8 text-center">No geographic user data yet.</p>
          ) : (
            <div className="h-64 w-full">
              <ResponsiveContainer width="100%" height="100%">
                <BarChart data={exec?.geographic_distribution || []}>
                  <CartesianGrid strokeDasharray="3 3" stroke="#27272a" />
                  <XAxis dataKey="country" tick={{ fontSize: 11, fill: '#a1a1aa' }} />
                  <YAxis tick={{ fontSize: 11, fill: '#a1a1aa' }} />
                  <Tooltip />
                  <Bar dataKey="users" fill="#10b981" radius={[6, 6, 0, 0]} />
                </BarChart>
              </ResponsiveContainer>
            </div>
          )}
        </div>
      </div>

      {/* Most-Watched Movies & Most-Watched Series */}
      <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
        <div className="glass-card p-6">
          <div className="flex items-center gap-2 text-zinc-900 dark:text-white font-semibold mb-4">
            <Film size={18} className="text-blue-500" />
            <span>Most-Watched Movies</span>
          </div>
          {(exec?.most_watched_movies?.length ?? 0) === 0 ? (
            <p className="text-xs text-zinc-500 py-6 text-center">No movie watch history recorded yet.</p>
          ) : (
            <div className="space-y-2.5 text-sm">
              {exec!.most_watched_movies.map((m, idx) => (
                <div key={m.movie_id} className="flex items-center justify-between p-2.5 rounded-xl bg-zinc-50 dark:bg-surface-900/60">
                  <span className="font-semibold text-zinc-900 dark:text-white truncate">
                    #{idx + 1} {m.title}
                  </span>
                  <span className="text-xs text-zinc-500 shrink-0 ml-2">
                    {m.views} views · {m.watch_hours}h
                  </span>
                </div>
              ))}
            </div>
          )}
        </div>

        <div className="glass-card p-6">
          <div className="flex items-center gap-2 text-zinc-900 dark:text-white font-semibold mb-4">
            <Tv size={18} className="text-amber-500" />
            <span>Most-Watched TV Series</span>
          </div>
          {(exec?.most_watched_series?.length ?? 0) === 0 ? (
            <p className="text-xs text-zinc-500 py-6 text-center">No series episode views recorded yet.</p>
          ) : (
            <div className="space-y-2.5 text-sm">
              {exec!.most_watched_series.map((s, idx) => (
                <div key={s.series_id} className="flex items-center justify-between p-2.5 rounded-xl bg-zinc-50 dark:bg-surface-900/60">
                  <span className="font-semibold text-zinc-900 dark:text-white truncate">
                    #{idx + 1} {s.title}
                  </span>
                  <span className="text-xs text-zinc-500 shrink-0 ml-2">
                    {s.views} episode views
                  </span>
                </div>
              ))}
            </div>
          )}
        </div>
      </div>

      <div className="glass-card p-6">
        <div className="flex items-center gap-2 text-zinc-900 dark:text-white font-semibold mb-6">
          <div className="p-1.5 rounded-lg bg-zinc-100 dark:bg-surface-800"><TrendingUp size={18} /></div>
          Top Content by Engagement
        </div>
        <div className="overflow-x-auto">
          <table className="data-table">
            <thead>
              <tr>
                <th>Title</th><th>Favorites</th><th>Watchlist</th><th>Playback Starts</th><th>Comments</th><th>Rating</th>
              </tr>
            </thead>
            <tbody>
              {rows.length === 0 && !loading && (
                <tr><td colSpan={6} className="text-center text-zinc-500">No engagement data recorded yet.</td></tr>
              )}
              {rows.map(r => (
                <tr key={r.movie_id}>
                  <td className="font-semibold text-zinc-900 dark:text-white">{r.title}</td>
                  <td>{r.favorites}</td>
                  <td>{r.watchlist_adds}</td>
                  <td>{r.playback_starts}</td>
                  <td>{r.comments}</td>
                  <td>{r.avg_rating != null ? `${r.avg_rating} (${r.ratings_count})` : '—'}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </div>
    </div>
  )
}
