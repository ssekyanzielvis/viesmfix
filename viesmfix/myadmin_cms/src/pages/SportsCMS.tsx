import { useState, useEffect } from 'react'
import { api } from '@/lib/api'
import {
  Activity,
  AlertCircle,
  Calendar,
  CheckCircle2,
  Clock,
  Database,
  Eye,
  Gauge,
  Link2,
  Play,
  Plus,
  RefreshCw,
  Search,
  Settings,
  ShieldCheck,
  Signal,
  Sliders,
  Trash2,
  Trophy,
  Unlink,
  Users,
  Video,
  Wifi,
  Zap,
} from 'lucide-react'

interface QuotaSummary {
  provider: string
  api_host: string
  api_key_configured: boolean
  subscription: {
    plan?: string
    active?: boolean
    end?: string | null
  }
  sync_enabled: boolean
  daily_limit: number
  requests_consumed: number
  remaining_requests: number
  reserved_admin_quota: number
  usage_percentage: number
  quota_mode: 'normal' | 'conservative' | 'critical' | 'exhausted' | string
  rate_limit_per_minute: number
  rate_limit_remaining_minute: number
  failed_requests: number
  cached_hits: number
  coalesced_hits: number
  requests_by_endpoint: Record<string, number>
  requests_by_source: Record<string, number>
  last_request_at: string | null
  last_sync_at: string | null
  next_sync_at: string | null
  last_latency_ms: number
  quota_reset_at: string
  live_poll_interval_seconds: number
  idle_poll_interval_seconds: number
  low_quota_threshold: number
  critical_quota_threshold: number
  cache_ttls: Record<string, number>
  feature_flags: Record<string, boolean>
  unsupported_signatures_count: number
}

interface CompetitionItem {
  league_id: number
  name: string
  type: string
  country: string
  country_code?: string
  logo?: string
  current_season: number
  priority: 'critical' | 'high' | 'normal' | 'low' | 'disabled'
  is_featured: boolean
  sort_order: number
}

interface FixtureItem {
  fixture_id: number
  id: string
  home_team: string
  away_team: string
  home_team_logo?: string
  away_team_logo?: string
  league: {
    id: string
    league_id: number
    name: string
    country?: string
    logo?: string
    priority?: string
  }
  kickoff_at: string
  status: string
  status_short: string
  clock?: string | null
  score: {
    home: number | null
    away: number | null
    home_score: number
    away_score: number
  }
  venue?: string | null
  priority: string
  has_authorized_stream: boolean
  broadcast_action: string
  broadcast_label: string
  stream_url?: string | null
  broadcast?: {
    broadcast_id?: string
    stream_url?: string
    access_tier?: string
    ppv_price?: number
    ppv_currency?: string
    is_verified_playable?: boolean
    status?: string
  } | null
}

interface RequestLogItem {
  id: number
  endpoint: string
  query_params: Record<string, any>
  source: string
  cache_hit: boolean
  coalesced: boolean
  http_status: number | null
  latency_ms: number | null
  quota_remaining: number | null
  error_message: string | null
  created_at: string
}

interface ViewerAnalytics {
  concurrent_viewers: number
  unique_viewers_24h: number
  peak_viewers_24h: number
  watch_hours_24h: number
  avg_duration_seconds: number
  buffering_events_24h: number
  playback_failures_24h: number
}

export default function SportsCMS() {
  const [activeTab, setActiveTab] = useState<'api_dashboard' | 'fixtures' | 'competitions' | 'broadcasts' | 'settings' | 'logs'>('api_dashboard')
  const [loading, setLoading] = useState(true)
  const [syncing, setSyncing] = useState(false)
  const [testingConn, setTestingConn] = useState(false)
  const [toast, setToast] = useState<{ type: 'success' | 'error'; text: string } | null>(null)

  const [quota, setQuota] = useState<QuotaSummary | null>(null)
  const [competitions, setCompetitions] = useState<CompetitionItem[]>([])
  const [fixtures, setFixtures] = useState<FixtureItem[]>([])
  const [logs, setLogs] = useState<RequestLogItem[]>([])
  const [viewerAnalytics, setViewerAnalytics] = useState<ViewerAnalytics | null>(null)
  const [cachedFixturesCount, setCachedFixturesCount] = useState(0)
  const [connectionReport, setConnectionReport] = useState<any | null>(null)

  const [fixtureDate, setFixtureDate] = useState(new Date().toISOString().split('T')[0])
  const [fixtureFilter, setFixtureFilter] = useState<'all' | 'live' | 'upcoming' | 'finished'>('all')
  const [searchQuery, setSearchQuery] = useState('')
  const [compSearch, setCompSearch] = useState('')

  // Broadcast Link Modal
  const [linkingFixture, setLinkingFixture] = useState<FixtureItem | null>(null)
  const [broadcastForm, setBroadcastForm] = useState({
    fixture_id: 0,
    title: '',
    stream_url: '',
    cloudflare_stream_id: '',
    highlight_url: '',
    access_tier: 'free',
    ppv_price: 5000,
    ppv_currency: 'UGX',
    is_verified_playable: true,
    drm_protected: false,
    status: 'live',
  })

  // Config form state
  const [configForm, setConfigForm] = useState({
    sync_enabled: true,
    daily_budget_limit: 100,
    reserved_admin_quota: 10,
    low_quota_threshold: 35,
    critical_quota_threshold: 15,
    live_poll_interval_seconds: 360,
    idle_poll_interval_seconds: 3600,
    enable_live_polling: true,
    enable_on_demand_stats: true,
    enable_predictions: true,
    enable_lineups: true,
    enable_standings: true,
    enable_notifications: true,
  })

  const notify = (text: string, type: 'success' | 'error' = 'success') => {
    setToast({ text, type })
    setTimeout(() => setToast(null), 5000)
  }

  const loadDashboard = async () => {
    setLoading(true)
    try {
      const [dashRes, fxRes] = await Promise.all([
        api.get('/sports/admin/dashboard'),
        api.get('/sports/fixtures', { params: { date: fixtureDate, limit: 100 } }),
      ])
      const d = dashRes.data
      if (d?.quota) {
        setQuota(d.quota)
        setConfigForm({
          sync_enabled: Boolean(d.quota.sync_enabled),
          daily_budget_limit: Number(d.quota.daily_limit || 100),
          reserved_admin_quota: Number(d.quota.reserved_admin_quota ?? 10),
          low_quota_threshold: Number(d.quota.low_quota_threshold ?? 35),
          critical_quota_threshold: Number(d.quota.critical_quota_threshold ?? 15),
          live_poll_interval_seconds: Number(d.quota.live_poll_interval_seconds || 360),
          idle_poll_interval_seconds: Number(d.quota.idle_poll_interval_seconds || 3600),
          enable_live_polling: Boolean(d.quota.feature_flags?.enable_live_polling ?? true),
          enable_on_demand_stats: Boolean(d.quota.feature_flags?.enable_on_demand_stats ?? true),
          enable_predictions: Boolean(d.quota.feature_flags?.enable_predictions ?? true),
          enable_lineups: Boolean(d.quota.feature_flags?.enable_lineups ?? true),
          enable_standings: Boolean(d.quota.feature_flags?.enable_standings ?? true),
          enable_notifications: Boolean(d.quota.feature_flags?.enable_notifications ?? true),
        })
      }
      if (Array.isArray(d?.competitions)) setCompetitions(d.competitions)
      if (Array.isArray(d?.request_history)) setLogs(d.request_history)
      if (d?.viewer_analytics) setViewerAnalytics(d.viewer_analytics)
      setCachedFixturesCount(Number(d?.cached_fixtures_count || 0))

      const fxList = fxRes.data?.fixtures || fxRes.data?.events || []
      if (Array.isArray(fxList)) setFixtures(fxList)
    } catch (err: any) {
      notify(err?.response?.data?.error || 'Failed to load API-Football dashboard', 'error')
    } finally {
      setLoading(false)
    }
  }

  const loadFixturesByDate = async (targetDate: string) => {
    try {
      const fxRes = await api.get('/sports/fixtures', { params: { date: targetDate, limit: 120 } })
      const fxList = fxRes.data?.fixtures || fxRes.data?.events || []
      if (Array.isArray(fxList)) setFixtures(fxList)
    } catch {
      // Keep existing
    }
  }

  useEffect(() => {
    loadDashboard()
  }, [])

  useEffect(() => {
    loadFixturesByDate(fixtureDate)
  }, [fixtureDate])

  const handleTestConnection = async () => {
    setTestingConn(true)
    try {
      const res = await api.post('/sports/admin/test-connection')
      setConnectionReport(res.data)
      if (res.data?.credentials_valid) {
        notify(`API-Football connected (${res.data.subscription?.plan || 'Free'} Plan · ${res.data.quota?.remaining_requests} requests remaining today)`)
      } else {
        notify('Connection test returned warnings — review diagnostic report below.', 'error')
      }
      await loadDashboard()
    } catch (err: any) {
      notify(err?.response?.data?.error || 'Connection verification failed', 'error')
    } finally {
      setTestingConn(false)
    }
  }

  const handleManualSync = async (syncType: string) => {
    setSyncing(true)
    try {
      const res = await api.post('/sports/admin/sync', { sync_type: syncType })
      if (res.data?.status === 'quota_exhausted') {
        notify(res.data.message, 'error')
      } else {
        notify(`Manual synchronization (${syncType}) completed. Remaining quota: ${res.data?.quota?.remaining_requests ?? '—'}`)
      }
      await loadDashboard()
    } catch (err: any) {
      notify(err?.response?.data?.error || 'Manual sync failed', 'error')
    } finally {
      setSyncing(false)
    }
  }

  const handlePriorityChange = async (leagueId: number, priority: CompetitionItem['priority']) => {
    try {
      await api.put(`/sports/admin/competitions/${leagueId}/priority`, { priority })
      setCompetitions(prev =>
        prev.map(c => (c.league_id === leagueId ? { ...c, priority } : c))
      )
      notify(`Updated competition #${leagueId} priority to ${priority.toUpperCase()}`)
    } catch {
      notify('Failed to update competition priority', 'error')
    }
  }

  const openBroadcastModal = (fx?: FixtureItem) => {
    if (fx) {
      setLinkingFixture(fx)
      setBroadcastForm({
        fixture_id: fx.fixture_id,
        title: `${fx.league?.name || 'Football'}: ${fx.home_team} vs ${fx.away_team}`,
        stream_url: fx.stream_url || fx.broadcast?.stream_url || '',
        cloudflare_stream_id: '',
        highlight_url: '',
        access_tier: fx.broadcast?.access_tier || 'free',
        ppv_price: fx.broadcast?.ppv_price || 5000,
        ppv_currency: fx.broadcast?.ppv_currency || 'UGX',
        is_verified_playable: fx.broadcast?.is_verified_playable ?? true,
        drm_protected: false,
        status: fx.status === 'live' ? 'live' : 'scheduled',
      })
    } else {
      setLinkingFixture({
        fixture_id: 0,
        id: '0',
        home_team: 'Home Team',
        away_team: 'Away Team',
        league: { id: '39', league_id: 39, name: 'Premier League' },
        kickoff_at: new Date().toISOString(),
        status: 'live',
        status_short: 'LIVE',
        score: { home: 0, away: 0, home_score: 0, away_score: 0 },
        priority: 'critical',
        has_authorized_stream: false,
        broadcast_action: 'follow_live_scores',
        broadcast_label: 'Follow Live Scores',
      })
      setBroadcastForm({
        fixture_id: 0,
        title: '',
        stream_url: '',
        cloudflare_stream_id: '',
        highlight_url: '',
        access_tier: 'free',
        ppv_price: 5000,
        ppv_currency: 'UGX',
        is_verified_playable: true,
        drm_protected: false,
        status: 'live',
      })
    }
  }

  const handleSaveBroadcast = async () => {
    if (!broadcastForm.fixture_id || !broadcastForm.stream_url.trim()) {
      notify('Fixture ID and Authorized Stream URL are required', 'error')
      return
    }
    try {
      await api.post('/sports/admin/broadcasts', broadcastForm)
      notify(`Authorized live broadcast linked to Fixture #${broadcastForm.fixture_id}`)
      setLinkingFixture(null)
      await loadDashboard()
    } catch (err: any) {
      notify(err?.response?.data?.error || 'Failed to link broadcast', 'error')
    }
  }

  const handleUnlinkBroadcast = async (fixtureId: number) => {
    try {
      await api.delete(`/sports/admin/broadcasts/${fixtureId}`)
      notify(`Unlinked video broadcast from Fixture #${fixtureId} (reverted to Follow Live Scores)`)
      await loadDashboard()
    } catch {
      notify('Failed to unlink broadcast', 'error')
    }
  }

  const handleSaveConfig = async () => {
    try {
      await api.put('/sports/admin/config', {
        sync_enabled: configForm.sync_enabled,
        daily_budget_limit: configForm.daily_budget_limit,
        reserved_admin_quota: configForm.reserved_admin_quota,
        low_quota_threshold: configForm.low_quota_threshold,
        critical_quota_threshold: configForm.critical_quota_threshold,
        live_poll_interval_seconds: configForm.live_poll_interval_seconds,
        idle_poll_interval_seconds: configForm.idle_poll_interval_seconds,
        feature_flags: {
          enable_live_polling: configForm.enable_live_polling,
          enable_on_demand_stats: configForm.enable_on_demand_stats,
          enable_predictions: configForm.enable_predictions,
          enable_lineups: configForm.enable_lineups,
          enable_standings: configForm.enable_standings,
          enable_notifications: configForm.enable_notifications,
        },
      })
      notify('API-Football quota budget and synchronization settings saved.')
      await loadDashboard()
    } catch {
      notify('Failed to save synchronization settings', 'error')
    }
  }

  const filteredFixtures = fixtures.filter(fx => {
    if (fixtureFilter !== 'all' && fx.status !== fixtureFilter) return false
    if (!searchQuery.trim()) return true
    const q = searchQuery.toLowerCase()
    return (
      fx.home_team?.toLowerCase().includes(q) ||
      fx.away_team?.toLowerCase().includes(q) ||
      fx.league?.name?.toLowerCase().includes(q) ||
      String(fx.fixture_id).includes(q)
    )
  })

  const filteredCompetitions = competitions.filter(c => {
    if (!compSearch.trim()) return true
    const q = compSearch.toLowerCase()
    return (
      c.name?.toLowerCase().includes(q) ||
      c.country?.toLowerCase().includes(q) ||
      String(c.league_id).includes(q)
    )
  })

  const quotaModeBadge = (mode?: string) => {
    switch (mode) {
      case 'normal':
        return 'bg-emerald-500/15 text-emerald-400 border-emerald-500/30'
      case 'conservative':
        return 'bg-amber-500/15 text-amber-400 border-amber-500/30'
      case 'critical':
        return 'bg-orange-500/15 text-orange-400 border-orange-500/30'
      case 'exhausted':
        return 'bg-red-500/15 text-red-400 border-red-500/30'
      default:
        return 'bg-zinc-500/15 text-zinc-400 border-zinc-500/30'
    }
  }

  return (
    <div className="space-y-6 text-zinc-900 dark:text-zinc-100">
      {/* Header */}
      <div className="flex flex-col md:flex-row md:items-center justify-between gap-4 border-b border-zinc-200 dark:border-zinc-800 pb-4">
        <div>
          <div className="flex items-center gap-2.5">
            <div className="p-2 rounded-xl bg-emerald-500/10 text-emerald-500 border border-emerald-500/20">
              <Trophy className="w-5 h-5" />
            </div>
            <div>
              <h1 className="text-2xl font-bold tracking-tight text-zinc-950 dark:text-white">
                Live Sports & API-Football Control Center
              </h1>
              <p className="text-xs text-zinc-500 dark:text-zinc-400">
                Primary Provider: API-Football V3 (API-Sports) · Intelligent Free-Tier Quota Manager & Authorized Broadcast Linker
              </p>
            </div>
          </div>
        </div>

        <div className="flex flex-wrap items-center gap-2">
          <button
            onClick={handleTestConnection}
            disabled={testingConn}
            className="px-3 py-2 rounded-xl text-xs font-semibold border border-zinc-200 dark:border-zinc-700 hover:bg-zinc-100 dark:hover:bg-zinc-800 flex items-center gap-1.5 transition-colors"
          >
            <Wifi className={`w-3.5 h-3.5 ${testingConn ? 'animate-ping text-emerald-400' : 'text-emerald-500'}`} />
            <span>{testingConn ? 'Verifying /status...' : 'Test API Connection'}</span>
          </button>

          <button
            onClick={() => handleManualSync('live_and_today')}
            disabled={syncing}
            className="px-3 py-2 rounded-xl text-xs font-semibold border border-zinc-200 dark:border-zinc-700 hover:bg-zinc-100 dark:hover:bg-zinc-800 flex items-center gap-1.5 transition-colors"
          >
            <RefreshCw className={`w-3.5 h-3.5 ${syncing ? 'animate-spin' : ''}`} />
            <span>{syncing ? 'Syncing...' : 'Sync Live & Today'}</span>
          </button>

          <button
            onClick={() => openBroadcastModal()}
            className="px-4 py-2 rounded-xl text-xs font-bold bg-emerald-600 hover:bg-emerald-500 text-white flex items-center gap-1.5 shadow-sm transition-all"
          >
            <Link2 className="w-3.5 h-3.5" />
            <span>Link Fixture Broadcast</span>
          </button>
        </div>
      </div>

      {/* Toast Notification */}
      {toast && (
        <div
          className={`p-3.5 rounded-xl text-xs flex items-center gap-2.5 border ${
            toast.type === 'success'
              ? 'bg-emerald-500/10 border-emerald-500/30 text-emerald-600 dark:text-emerald-300'
              : 'bg-red-500/10 border-red-500/30 text-red-600 dark:text-red-300'
          }`}
        >
          {toast.type === 'success' ? <CheckCircle2 className="w-4 h-4" /> : <AlertCircle className="w-4 h-4" />}
          <span className="font-semibold">{toast.text}</span>
        </div>
      )}

      {/* Top KPI Cards */}
      <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-5 gap-4">
        <div className="p-4 rounded-xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 shadow-sm">
          <div className="flex items-center justify-between text-xs text-zinc-500 dark:text-zinc-400">
            <span>API-Football Status</span>
            <ShieldCheck className="w-4 h-4 text-emerald-500" />
          </div>
          <div className="mt-2 flex items-baseline justify-between">
            <span className="text-lg font-bold text-zinc-900 dark:text-white">
              {quota?.api_key_configured ? 'Connected' : 'Unconfigured'}
            </span>
            <span className="text-xs px-2 py-0.5 rounded-full bg-emerald-500/15 text-emerald-400 font-semibold">
              {quota?.subscription?.plan || 'Free'} Plan
            </span>
          </div>
          <p className="mt-1 text-[11px] text-zinc-500 truncate">
            Latency: {quota?.last_latency_ms || 0} ms · {quota?.sync_enabled ? 'Auto-Sync ON' : 'Sync Paused'}
          </p>
        </div>

        <div className="p-4 rounded-xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 shadow-sm">
          <div className="flex items-center justify-between text-xs text-zinc-500 dark:text-zinc-400">
            <span>Daily Quota Used</span>
            <Gauge className="w-4 h-4 text-blue-500" />
          </div>
          <div className="mt-2 flex items-baseline justify-between">
            <span className="text-lg font-bold text-zinc-900 dark:text-white">
              {quota?.requests_consumed ?? 0} / {quota?.daily_limit ?? 100}
            </span>
            <span className="text-xs font-semibold text-blue-400">{quota?.usage_percentage ?? 0}%</span>
          </div>
          <div className="mt-2 w-full h-1.5 bg-zinc-200 dark:bg-zinc-800 rounded-full overflow-hidden">
            <div
              className={`h-full transition-all ${
                (quota?.usage_percentage || 0) >= 85
                  ? 'bg-red-500'
                  : (quota?.usage_percentage || 0) >= 65
                  ? 'bg-amber-500'
                  : 'bg-emerald-500'
              }`}
              style={{ width: `${Math.min(100, quota?.usage_percentage || 0)}%` }}
            />
          </div>
        </div>

        <div className="p-4 rounded-xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 shadow-sm">
          <div className="flex items-center justify-between text-xs text-zinc-500 dark:text-zinc-400">
            <span>Remaining Today</span>
            <Zap className="w-4 h-4 text-amber-500" />
          </div>
          <div className="mt-2 flex items-baseline justify-between">
            <span className="text-lg font-bold text-zinc-900 dark:text-white">
              {quota?.remaining_requests ?? 100} req
            </span>
            <span className={`text-[11px] px-2 py-0.5 rounded-full border font-semibold uppercase ${quotaModeBadge(quota?.quota_mode)}`}>
              {quota?.quota_mode || 'normal'}
            </span>
          </div>
          <p className="mt-1 text-[11px] text-zinc-500">
            Reserved Admin Buffer: {quota?.reserved_admin_quota ?? 10} req
          </p>
        </div>

        <div className="p-4 rounded-xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 shadow-sm">
          <div className="flex items-center justify-between text-xs text-zinc-500 dark:text-zinc-400">
            <span>Cache Efficiency</span>
            <Database className="w-4 h-4 text-purple-500" />
          </div>
          <div className="mt-2 flex items-baseline justify-between">
            <span className="text-lg font-bold text-zinc-900 dark:text-white">
              {quota?.cached_hits ?? 0} hits
            </span>
            <span className="text-xs text-purple-400 font-semibold">
              {quota?.coalesced_hits ?? 0} coalesced
            </span>
          </div>
          <p className="mt-1 text-[11px] text-zinc-500">
            Stored Fixtures in Supabase: {cachedFixturesCount}
          </p>
        </div>

        <div className="p-4 rounded-xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 shadow-sm">
          <div className="flex items-center justify-between text-xs text-zinc-500 dark:text-zinc-400">
            <span>Genuine Live Viewers</span>
            <Eye className="w-4 h-4 text-rose-500" />
          </div>
          <div className="mt-2 flex items-baseline justify-between">
            <span className="text-lg font-bold text-zinc-900 dark:text-white">
              {viewerAnalytics?.concurrent_viewers ?? 0} active
            </span>
            <span className="text-xs text-rose-400 font-semibold">
              {viewerAnalytics?.unique_viewers_24h ?? 0} unique (24h)
            </span>
          </div>
          <p className="mt-1 text-[11px] text-zinc-500">
            Watch Hours (24h): {viewerAnalytics?.watch_hours_24h ?? 0}h
          </p>
        </div>
      </div>

      {/* Navigation Tabs */}
      <div className="flex space-x-1 bg-zinc-100 dark:bg-surface-900/60 p-1 rounded-xl border border-zinc-200 dark:border-surface-800 overflow-x-auto">
        {[
          { id: 'api_dashboard', icon: Gauge, label: 'API-Football Quota & Status' },
          { id: 'fixtures', icon: Calendar, label: `Fixtures & Broadcasts (${fixtures.length})` },
          { id: 'competitions', icon: Trophy, label: `Competitions & Priorities (${competitions.length})` },
          { id: 'settings', icon: Sliders, label: 'Adaptive Sync & Cache Settings' },
          { id: 'logs', icon: Activity, label: `Request History (${logs.length})` },
        ].map(tab => (
          <button
            key={tab.id}
            onClick={() => setActiveTab(tab.id as any)}
            className={`flex items-center space-x-2 py-2 px-3.5 rounded-lg text-xs font-semibold whitespace-nowrap transition-all ${
              activeTab === tab.id
                ? 'bg-white dark:bg-surface-800 text-zinc-900 dark:text-white shadow-sm'
                : 'text-zinc-600 dark:text-zinc-400 hover:text-zinc-900 dark:hover:text-white'
            }`}
          >
            <tab.icon className="w-3.5 h-3.5" />
            <span>{tab.label}</span>
          </button>
        ))}
      </div>

      {/* TAB 1: API-FOOTBALL QUOTA & STATUS */}
      {activeTab === 'api_dashboard' && (
        <div className="space-y-6">
          {connectionReport && (
            <div className="p-4 rounded-xl bg-emerald-500/5 border border-emerald-500/25 space-y-2">
              <div className="flex items-center justify-between">
                <h3 className="text-sm font-bold text-emerald-400 flex items-center gap-2">
                  <CheckCircle2 className="w-4 h-4" />
                  Live API-Football `/status` Verification Report
                </h3>
                <span className="text-xs text-zinc-400">{connectionReport.checked_at}</span>
              </div>
              <div className="grid grid-cols-2 md:grid-cols-4 gap-3 text-xs">
                <div>
                  <span className="text-zinc-400">Credentials:</span>{' '}
                  <strong className="text-white">{connectionReport.credentials_valid ? 'Valid' : 'Invalid'}</strong>
                </div>
                <div>
                  <span className="text-zinc-400">Plan:</span>{' '}
                  <strong className="text-white">{connectionReport.subscription?.plan || 'Free'}</strong>
                </div>
                <div>
                  <span className="text-zinc-400">Daily Allowance:</span>{' '}
                  <strong className="text-white">
                    {connectionReport.quota?.requests_consumed} / {connectionReport.quota?.daily_limit}
                  </strong>
                </div>
                <div>
                  <span className="text-zinc-400">Rate Limit:</span>{' '}
                  <strong className="text-white">{connectionReport.quota?.rate_limit_per_minute} req/min</strong>
                </div>
              </div>
            </div>
          )}

          <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
            {/* Requests by Endpoint */}
            <div className="p-5 rounded-xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 space-y-4">
              <div className="flex items-center justify-between">
                <h3 className="text-sm font-bold text-zinc-900 dark:text-white">Requests Consumed by Endpoint Today</h3>
                <span className="text-xs text-zinc-400">Resets at 00:00 UTC</span>
              </div>
              {quota && Object.keys(quota.requests_by_endpoint || {}).length > 0 ? (
                <div className="space-y-2.5">
                  {Object.entries(quota.requests_by_endpoint).map(([ep, count]) => (
                    <div key={ep} className="flex items-center justify-between text-xs">
                      <code className="font-mono text-emerald-400 bg-zinc-900 px-2 py-0.5 rounded">/{ep}</code>
                      <span className="font-bold">{count} req</span>
                    </div>
                  ))}
                </div>
              ) : (
                <p className="text-xs text-zinc-500 py-4">
                  No billable endpoint calls recorded in the current server session yet (serving from L1/L2 cache).
                </p>
              )}

              <div className="pt-3 border-t border-zinc-200 dark:border-zinc-800 grid grid-cols-2 gap-3 text-xs">
                <div>
                  <span className="text-zinc-500 block">Last Successful Sync</span>
                  <span className="font-medium">
                    {quota?.last_sync_at ? new Date(quota.last_sync_at).toLocaleTimeString() : 'Cached / On-Demand'}
                  </span>
                </div>
                <div>
                  <span className="text-zinc-500 block">Next Adaptive Sync</span>
                  <span className="font-medium">
                    {quota?.next_sync_at ? new Date(quota.next_sync_at).toLocaleTimeString() : 'Adaptive On-Demand'}
                  </span>
                </div>
              </div>
            </div>

            {/* Authorized Manual Sync Triggers */}
            <div className="p-5 rounded-xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 space-y-4">
              <div>
                <h3 className="text-sm font-bold text-zinc-900 dark:text-white">Quota-Safe Manual Synchronization</h3>
                <p className="text-xs text-zinc-500 mt-0.5">
                  Each action uses consolidated API-Football calls and updates the shared Supabase sports repository.
                </p>
              </div>
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                <button
                  onClick={() => handleManualSync('live')}
                  disabled={syncing}
                  className="p-3 rounded-xl border border-zinc-200 dark:border-zinc-800 hover:border-emerald-500/40 text-left transition-all"
                >
                  <div className="flex items-center justify-between text-xs font-bold text-emerald-400">
                    <span>Sync All Live Matches</span>
                    <span>1 req</span>
                  </div>
                  <p className="text-[11px] text-zinc-500 mt-1">
                    Consolidated `GET /fixtures?live=all` across all competitions worldwide.
                  </p>
                </button>

                <button
                  onClick={() => handleManualSync('today')}
                  disabled={syncing}
                  className="p-3 rounded-xl border border-zinc-200 dark:border-zinc-800 hover:border-blue-500/40 text-left transition-all"
                >
                  <div className="flex items-center justify-between text-xs font-bold text-blue-400">
                    <span>Sync Today's Fixtures</span>
                    <span>1 req</span>
                  </div>
                  <p className="text-[11px] text-zinc-500 mt-1">
                    Consolidated `GET /fixtures?date=today` cached for 6 hours in Supabase.
                  </p>
                </button>

                <button
                  onClick={() => handleManualSync('competitions')}
                  disabled={syncing}
                  className="p-3 rounded-xl border border-zinc-200 dark:border-zinc-800 hover:border-purple-500/40 text-left transition-all"
                >
                  <div className="flex items-center justify-between text-xs font-bold text-purple-400">
                    <span>Discover Competitions</span>
                    <span>1 req</span>
                  </div>
                  <p className="text-[11px] text-zinc-500 mt-1">
                    Refreshes `GET /leagues?current=true` and active season coverage (cached 7 days).
                  </p>
                </button>

                <button
                  onClick={handleTestConnection}
                  disabled={testingConn}
                  className="p-3 rounded-xl border border-zinc-200 dark:border-zinc-800 hover:border-amber-500/40 text-left transition-all"
                >
                  <div className="flex items-center justify-between text-xs font-bold text-amber-400">
                    <span>Refresh Quota Ledger</span>
                    <span>0 req (Free)</span>
                  </div>
                  <p className="text-[11px] text-zinc-500 mt-1">
                    Calls `GET /status` which consumes 0 daily quota requests.
                  </p>
                </button>
              </div>
            </div>
          </div>
        </div>
      )}

      {/* TAB 2: FIXTURES & AUTHORIZED BROADCAST LINKER */}
      {activeTab === 'fixtures' && (
        <div className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-xl overflow-hidden shadow-sm">
          <div className="p-4 border-b border-zinc-200 dark:border-surface-800 flex flex-wrap items-center justify-between gap-3">
            <div className="flex flex-wrap items-center gap-2">
              <div className="relative w-60">
                <Search className="w-4 h-4 absolute left-3 top-1/2 -translate-y-1/2 text-zinc-400" />
                <input
                  type="text"
                  value={searchQuery}
                  onChange={e => setSearchQuery(e.target.value)}
                  placeholder="Search team, league, ID..."
                  className="input-field pl-9 py-1.5 text-xs"
                />
              </div>

              <input
                type="date"
                value={fixtureDate}
                onChange={e => setFixtureDate(e.target.value)}
                className="input-field py-1.5 text-xs w-40"
              />

              <div className="flex rounded-lg bg-zinc-100 dark:bg-zinc-800 p-0.5 text-xs">
                {(['all', 'live', 'upcoming', 'finished'] as const).map(st => (
                  <button
                    key={st}
                    onClick={() => setFixtureFilter(st)}
                    className={`px-2.5 py-1 rounded-md capitalize font-medium ${
                      fixtureFilter === st ? 'bg-emerald-600 text-white' : 'text-zinc-400 hover:text-white'
                    }`}
                  >
                    {st}
                  </button>
                ))}
              </div>
            </div>

            <span className="text-xs text-zinc-400">
              Unlinked matches show <strong>Follow Live Scores</strong> · Linked matches show <strong>Watch Live</strong>
            </span>
          </div>

          <div className="overflow-x-auto">
            <table className="data-table text-xs">
              <thead>
                <tr>
                  <th>ID</th>
                  <th>Matchup</th>
                  <th>Competition</th>
                  <th>Kickoff / Clock</th>
                  <th>Score</th>
                  <th>Broadcast Mode</th>
                  <th className="text-right">Action</th>
                </tr>
              </thead>
              <tbody>
                {filteredFixtures.map(fx => (
                  <tr key={fx.fixture_id}>
                    <td className="font-mono text-zinc-400">#{fx.fixture_id}</td>
                    <td>
                      <div className="flex items-center gap-2">
                        {fx.home_team_logo && <img src={fx.home_team_logo} alt="" className="w-5 h-5 object-contain" />}
                        <span className="font-semibold text-zinc-900 dark:text-white">{fx.home_team}</span>
                        <span className="text-zinc-500">vs</span>
                        {fx.away_team_logo && <img src={fx.away_team_logo} alt="" className="w-5 h-5 object-contain" />}
                        <span className="font-semibold text-zinc-900 dark:text-white">{fx.away_team}</span>
                      </div>
                    </td>
                    <td>
                      <div className="flex items-center gap-1.5">
                        {fx.league?.logo && <img src={fx.league.logo} alt="" className="w-4 h-4 object-contain" />}
                        <span>{fx.league?.name}</span>
                      </div>
                    </td>
                    <td>
                      {fx.status === 'live' ? (
                        <span className="px-2 py-0.5 rounded-full bg-red-500/20 text-red-400 font-bold animate-pulse">
                          LIVE · {fx.clock || fx.status_short}
                        </span>
                      ) : (
                        <span className="text-zinc-400">
                          {fx.kickoff_at ? new Date(fx.kickoff_at).toLocaleString() : fx.status_short}
                        </span>
                      )}
                    </td>
                    <td className="font-bold text-sm">
                      {fx.status === 'upcoming'
                        ? '– : –'
                        : `${fx.score?.home_score ?? 0} - ${fx.score?.away_score ?? 0}`}
                    </td>
                    <td>
                      {fx.has_authorized_stream ? (
                        <span className="inline-flex items-center gap-1 px-2.5 py-0.5 rounded-full bg-emerald-500/15 text-emerald-400 font-semibold">
                          <Video className="w-3.5 h-3.5" />
                          {fx.broadcast_label}
                        </span>
                      ) : (
                        <span className="inline-flex items-center gap-1 px-2.5 py-0.5 rounded-full bg-zinc-500/15 text-zinc-400">
                          <Activity className="w-3.5 h-3.5" />
                          Follow Live Scores
                        </span>
                      )}
                    </td>
                    <td className="text-right space-x-2">
                      <button
                        onClick={() => openBroadcastModal(fx)}
                        className="px-2.5 py-1 rounded-lg bg-emerald-600/20 hover:bg-emerald-600/30 text-emerald-400 font-semibold text-xs inline-flex items-center gap-1"
                      >
                        <Link2 className="w-3 h-3" />
                        <span>{fx.has_authorized_stream ? 'Edit Stream' : 'Link Stream'}</span>
                      </button>
                      {fx.has_authorized_stream && (
                        <button
                          onClick={() => handleUnlinkBroadcast(fx.fixture_id)}
                          className="p-1 rounded-lg text-zinc-400 hover:text-red-400"
                          title="Unlink Stream"
                        >
                          <Unlink className="w-3.5 h-3.5" />
                        </button>
                      )}
                    </td>
                  </tr>
                ))}
                {filteredFixtures.length === 0 && (
                  <tr>
                    <td colSpan={7} className="text-center py-10 text-zinc-500">
                      No fixtures cached for this filter yet. Click "Sync Live & Today" above to fetch from API-Football.
                    </td>
                  </tr>
                )}
              </tbody>
            </table>
          </div>
        </div>
      )}

      {/* TAB 3: COMPETITIONS & PRIORITIES */}
      {activeTab === 'competitions' && (
        <div className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-xl overflow-hidden shadow-sm">
          <div className="p-4 border-b border-zinc-200 dark:border-surface-800 flex items-center justify-between">
            <div className="relative w-72">
              <Search className="w-4 h-4 absolute left-3 top-1/2 -translate-y-1/2 text-zinc-400" />
              <input
                type="text"
                value={compSearch}
                onChange={e => setCompSearch(e.target.value)}
                placeholder="Search competitions (e.g. Uganda, Premier League, CAF)..."
                className="input-field pl-9 py-1.5 text-xs"
              />
            </div>
            <span className="text-xs text-zinc-400">
              High-priority competitions receive first share of the daily 100-request budget.
            </span>
          </div>

          <div className="overflow-x-auto">
            <table className="data-table text-xs">
              <thead>
                <tr>
                  <th>League ID</th>
                  <th>Competition</th>
                  <th>Country</th>
                  <th>Type</th>
                  <th>Current Season</th>
                  <th>Priority Tier</th>
                </tr>
              </thead>
              <tbody>
                {filteredCompetitions.map(comp => (
                  <tr key={comp.league_id}>
                    <td className="font-mono text-zinc-400">#{comp.league_id}</td>
                    <td>
                      <div className="flex items-center gap-2.5">
                        {comp.logo && <img src={comp.logo} alt="" className="w-5 h-5 object-contain" />}
                        <span className="font-semibold text-zinc-900 dark:text-white">{comp.name}</span>
                      </div>
                    </td>
                    <td>{comp.country}</td>
                    <td>{comp.type}</td>
                    <td>{comp.current_season}</td>
                    <td>
                      <select
                        value={comp.priority}
                        onChange={e => handlePriorityChange(comp.league_id, e.target.value as any)}
                        className="bg-zinc-100 dark:bg-zinc-800 border border-zinc-300 dark:border-zinc-700 rounded-lg px-2.5 py-1 text-xs font-semibold"
                      >
                        <option value="critical">CRITICAL (Always Prioritized)</option>
                        <option value="high">HIGH</option>
                        <option value="normal">NORMAL</option>
                        <option value="low">LOW</option>
                        <option value="disabled">DISABLED (Excluded from Sync)</option>
                      </select>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>
      )}

      {/* TAB 4: ADAPTIVE SYNC & CACHE SETTINGS */}
      {activeTab === 'settings' && (
        <div className="p-6 rounded-xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 space-y-6">
          <div className="flex items-center justify-between border-b border-zinc-200 dark:border-zinc-800 pb-4">
            <div>
              <h3 className="text-base font-bold text-zinc-900 dark:text-white">
                API-Football Free-Tier Quota & Adaptive Synchronization Policy
              </h3>
              <p className="text-xs text-zinc-500">
                Configure request budget reservation, polling cadence, and feature switches.
              </p>
            </div>
            <button
              onClick={handleSaveConfig}
              className="px-4 py-2 rounded-xl text-xs font-bold bg-emerald-600 hover:bg-emerald-500 text-white"
            >
              Save Policy Changes
            </button>
          </div>

          <div className="grid grid-cols-1 md:grid-cols-3 gap-4 text-xs">
            <div className="p-4 rounded-xl border border-zinc-200 dark:border-zinc-800 space-y-2">
              <label className="font-semibold block">Daily Request Allowance</label>
              <input
                type="number"
                value={configForm.daily_budget_limit}
                onChange={e => setConfigForm({ ...configForm, daily_budget_limit: Number(e.target.value) })}
                className="input-field py-1.5"
              />
              <p className="text-[11px] text-zinc-500">Free Plan default: 100 requests/day</p>
            </div>

            <div className="p-4 rounded-xl border border-zinc-200 dark:border-zinc-800 space-y-2">
              <label className="font-semibold block">Reserved Admin & Diagnostics Buffer</label>
              <input
                type="number"
                value={configForm.reserved_admin_quota}
                onChange={e => setConfigForm({ ...configForm, reserved_admin_quota: Number(e.target.value) })}
                className="input-field py-1.5"
              />
              <p className="text-[11px] text-zinc-500">Protects emergency admin capacity (recommended: 10)</p>
            </div>

            <div className="p-4 rounded-xl border border-zinc-200 dark:border-zinc-800 space-y-2">
              <label className="font-semibold block">Active Live Poll Interval (Seconds)</label>
              <input
                type="number"
                value={configForm.live_poll_interval_seconds}
                onChange={e => setConfigForm({ ...configForm, live_poll_interval_seconds: Number(e.target.value) })}
                className="input-field py-1.5"
              />
              <p className="text-[11px] text-zinc-500">Consolidated `/fixtures?live=all` cadence during live matches</p>
            </div>
          </div>

          <div className="grid grid-cols-1 sm:grid-cols-2 md:grid-cols-3 gap-3 text-xs">
            {[
              { key: 'sync_enabled', label: 'Master Synchronization Enabled' },
              { key: 'enable_live_polling', label: 'Consolidated Live Score Polling' },
              { key: 'enable_on_demand_stats', label: 'On-Demand Match Statistics' },
              { key: 'enable_lineups', label: 'Starting Lineups & Formations' },
              { key: 'enable_predictions', label: 'Match Predictions (Estimates)' },
              { key: 'enable_notifications', label: 'Goal & Kickoff Notifications' },
            ].map(item => (
              <label
                key={item.key}
                className="flex items-center justify-between p-3.5 rounded-xl border border-zinc-200 dark:border-zinc-800 cursor-pointer"
              >
                <span className="font-semibold">{item.label}</span>
                <input
                  type="checkbox"
                  checked={Boolean((configForm as any)[item.key])}
                  onChange={e => setConfigForm({ ...configForm, [item.key]: e.target.checked })}
                  className="w-4 h-4 accent-emerald-500"
                />
              </label>
            ))}
          </div>
        </div>
      )}

      {/* TAB 5: REQUEST AUDIT LOGS */}
      {activeTab === 'logs' && (
        <div className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-xl overflow-hidden shadow-sm">
          <div className="overflow-x-auto">
            <table className="data-table text-xs">
              <thead>
                <tr>
                  <th>Timestamp</th>
                  <th>Endpoint</th>
                  <th>Parameters</th>
                  <th>Source</th>
                  <th>Delivery</th>
                  <th>HTTP</th>
                  <th>Latency</th>
                  <th>Quota Left</th>
                </tr>
              </thead>
              <tbody>
                {logs.map(log => (
                  <tr key={log.id}>
                    <td className="text-zinc-400">{new Date(log.created_at).toLocaleTimeString()}</td>
                    <td>
                      <code className="font-mono text-emerald-400">/{log.endpoint}</code>
                    </td>
                    <td className="font-mono text-[11px] text-zinc-400">
                      {JSON.stringify(log.query_params || {})}
                    </td>
                    <td>{log.source}</td>
                    <td>
                      {log.cache_hit ? (
                        <span className="px-2 py-0.5 rounded bg-purple-500/15 text-purple-400 font-semibold">
                          Cached
                        </span>
                      ) : log.coalesced ? (
                        <span className="px-2 py-0.5 rounded bg-blue-500/15 text-blue-400 font-semibold">
                          Coalesced
                        </span>
                      ) : (
                        <span className="px-2 py-0.5 rounded bg-emerald-500/15 text-emerald-400 font-semibold">
                          Upstream API
                        </span>
                      )}
                    </td>
                    <td>{log.http_status ?? '—'}</td>
                    <td>{log.latency_ms != null ? `${log.latency_ms} ms` : '—'}</td>
                    <td className="font-bold">{log.quota_remaining ?? '—'}</td>
                  </tr>
                ))}
                {logs.length === 0 && (
                  <tr>
                    <td colSpan={8} className="text-center py-8 text-zinc-500">
                      No upstream API-Football calls logged yet.
                    </td>
                  </tr>
                )}
              </tbody>
            </table>
          </div>
        </div>
      )}

      {/* Broadcast Link Modal */}
      {linkingFixture && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/70 backdrop-blur-sm">
          <div className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-zinc-800 rounded-2xl shadow-2xl w-full max-w-xl overflow-hidden">
            <div className="p-5 border-b border-zinc-200 dark:border-zinc-800 flex items-center justify-between">
              <h3 className="text-base font-bold text-zinc-900 dark:text-white flex items-center gap-2">
                <Video className="w-4 h-4 text-emerald-500" />
                Link Authorized Live Video Broadcast to API-Football Fixture
              </h3>
              <button onClick={() => setLinkingFixture(null)} className="text-zinc-400 hover:text-white text-xl">
                &times;
              </button>
            </div>

            <div className="p-5 space-y-4 text-xs">
              <div className="grid grid-cols-2 gap-3">
                <div>
                  <label className="font-semibold block mb-1">API-Football Fixture ID</label>
                  <input
                    type="number"
                    value={broadcastForm.fixture_id}
                    onChange={e => setBroadcastForm({ ...broadcastForm, fixture_id: Number(e.target.value) })}
                    className="input-field py-1.5"
                  />
                </div>
                <div>
                  <label className="font-semibold block mb-1">Required Entitlement Tier</label>
                  <select
                    value={broadcastForm.access_tier}
                    onChange={e => setBroadcastForm({ ...broadcastForm, access_tier: e.target.value })}
                    className="input-field py-1.5"
                  >
                    <option value="free">Free (All Viewers)</option>
                    <option value="silver">SILVER Plan & Above</option>
                    <option value="gold">GOLD Plan & Above</option>
                    <option value="diamond">DIAMOND Plan Only</option>
                    <option value="ppv">Pay-Per-View (PPV)</option>
                  </select>
                </div>
              </div>

              <div>
                <label className="font-semibold block mb-1">Broadcast Title</label>
                <input
                  type="text"
                  value={broadcastForm.title}
                  onChange={e => setBroadcastForm({ ...broadcastForm, title: e.target.value })}
                  placeholder="e.g. Premier League: Arsenal vs Chelsea (4K Live)"
                  className="input-field py-1.5"
                />
              </div>

              <div>
                <label className="font-semibold block mb-1">Authorized Cloudflare Stream / HLS Manifest URL (.m3u8)</label>
                <input
                  type="text"
                  value={broadcastForm.stream_url}
                  onChange={e => setBroadcastForm({ ...broadcastForm, stream_url: e.target.value })}
                  placeholder="https://customer-...cloudflarestream.com/.../manifest/video.m3u8"
                  className="input-field py-1.5 font-mono"
                />
              </div>

              <div>
                <label className="font-semibold block mb-1">Optional Match Highlights Stream URL</label>
                <input
                  type="text"
                  value={broadcastForm.highlight_url}
                  onChange={e => setBroadcastForm({ ...broadcastForm, highlight_url: e.target.value })}
                  placeholder="https://..."
                  className="input-field py-1.5 font-mono"
                />
              </div>

              <label className="flex items-center gap-2 cursor-pointer pt-1">
                <input
                  type="checkbox"
                  checked={broadcastForm.is_verified_playable}
                  onChange={e => setBroadcastForm({ ...broadcastForm, is_verified_playable: e.target.checked })}
                  className="w-4 h-4 accent-emerald-500"
                />
                <span>Stream is verified playable (enables "Watch Live" button in Flutter app)</span>
              </label>
            </div>

            <div className="p-4 border-t border-zinc-200 dark:border-zinc-800 flex justify-end gap-2">
              <button
                onClick={() => setLinkingFixture(null)}
                className="px-4 py-2 rounded-xl text-xs font-semibold border border-zinc-300 dark:border-zinc-700"
              >
                Cancel
              </button>
              <button
                onClick={handleSaveBroadcast}
                className="px-4 py-2 rounded-xl text-xs font-bold bg-emerald-600 hover:bg-emerald-500 text-white"
              >
                Save Authorized Broadcast
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  )
}
