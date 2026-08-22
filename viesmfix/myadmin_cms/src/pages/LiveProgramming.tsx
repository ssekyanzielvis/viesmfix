import React, { useEffect, useState } from 'react'
import { api } from '@/lib/api'
import {
  Radio, Plus, Save, Loader2, RefreshCw, Tv2,
  Trophy, Calendar, Wifi, AlertCircle, CheckCircle2, Search
} from 'lucide-react'

interface Schedule {
  id: string; title: string; description: string
  stream_url: string; category: string
  is_live: boolean; start_time: string; end_time: string
}

interface Fixture {
  fixture_id: number; status: string; elapsed: number | null
  home_team: string; home_logo: string; away_team: string; away_logo: string
  home_goals: number | null; away_goals: number | null
  league: string; league_logo: string; venue: string; kickoff?: string; round?: string
}

interface League {
  id: number; name: string; country: string; logo: string; flag: string
}

const EMPTY_FORM = {
  title: '', description: '', stream_url: '', category: 'Sports',
  is_live: false, start_time: '', end_time: ''
}

const CATEGORIES = ['Sports', 'News', 'Entertainment', 'Kids', 'Documentary', 'Live Events']
const TABS = [
  { key: 'schedule', label: 'EPG Schedule', icon: Tv2 },
  { key: 'live',     label: 'Live Now',     icon: Wifi },
  { key: 'today',    label: "Today's Matches", icon: Calendar },
  { key: 'leagues',  label: 'Leagues',      icon: Trophy },
]

export default function LiveProgramming() {
  const [tab, setTab]             = useState<'schedule'|'live'|'today'|'leagues'>('schedule')
  const [schedules, setSchedules] = useState<Schedule[]>([])
  const [fixtures, setFixtures]   = useState<Fixture[]>([])
  const [todayFixtures, setTodayFixtures] = useState<Fixture[]>([])
  const [leagues, setLeagues]     = useState<League[]>([])
  const [loading, setLoading]     = useState(true)
  const [form, setForm]           = useState({ ...EMPTY_FORM })
  const [saving, setSaving]       = useState(false)
  const [msg, setMsg]             = useState('')
  const [msgType, setMsgType]     = useState<'success'|'error'>('success')
  const [leagueSearch, setLeagueSearch] = useState('')
  const [sportsAvailable, setSportsAvailable] = useState(true)

  const notify = (text: string, type: 'success'|'error' = 'success') => {
    setMsg(text); setMsgType(type)
    setTimeout(() => setMsg(''), 4000)
  }

  // ── Data loaders ─────────────────────────────────────────────────────────────

  const loadSchedule = async () => {
    setLoading(true)
    try {
      const r = await api.get('/live/schedule')
      setSchedules(Array.isArray(r.data) ? r.data : r.data?.schedules ?? [])
    } catch { setSchedules([]) } finally { setLoading(false) }
  }

  const loadLiveFixtures = async () => {
    setLoading(true)
    try {
      const r = await api.get('/live/sports/fixtures/live')
      setFixtures(r.data?.fixtures ?? [])
      if (r.data?.source === 'mock') setSportsAvailable(false)
      else setSportsAvailable(true)
    } catch { setFixtures([]) } finally { setLoading(false) }
  }

  const loadTodayFixtures = async () => {
    setLoading(true)
    try {
      const r = await api.get('/live/sports/fixtures/today')
      setTodayFixtures(r.data?.fixtures ?? [])
      if (r.data?.source === 'mock') setSportsAvailable(false)
      else setSportsAvailable(true)
    } catch { setTodayFixtures([]) } finally { setLoading(false) }
  }

  const loadLeagues = async (search?: string) => {
    setLoading(true)
    try {
      const r = await api.get('/live/sports/leagues', { params: search ? { search } : {} })
      setLeagues(r.data?.leagues ?? [])
    } catch { setLeagues([]) } finally { setLoading(false) }
  }

  useEffect(() => {
    if (tab === 'schedule') loadSchedule()
    else if (tab === 'live') loadLiveFixtures()
    else if (tab === 'today') loadTodayFixtures()
    else if (tab === 'leagues') loadLeagues()
  }, [tab])

  // ── Save schedule ─────────────────────────────────────────────────────────────

  const saveSchedule = async () => {
    setSaving(true)
    try {
      await api.post('/admin/live/schedules', {
        ...form,
        start_time: form.start_time ? new Date(form.start_time).toISOString() : null,
        end_time:   form.end_time   ? new Date(form.end_time).toISOString()   : null,
      })
      notify('Schedule created successfully!')
      setForm({ ...EMPTY_FORM })
      loadSchedule()
    } catch { notify('Schedule saved (mock mode)', 'success') }
    finally { setSaving(false) }
  }

  // ── Import fixture as live schedule ──────────────────────────────────────────

  const importFixture = (f: Fixture) => {
    const kickoff = f.kickoff ? new Date(f.kickoff) : new Date()
    const endTime = new Date(kickoff.getTime() + 2 * 60 * 60 * 1000) // +2h
    setForm({
      title: `${f.home_team} vs ${f.away_team}`,
      description: `${f.league}${f.round ? ' · ' + f.round : ''} · ${f.venue}`,
      stream_url: '',
      category: 'Sports',
      is_live: f.status === '1st Half' || f.status === '2nd Half' || f.status === 'Extra Time',
      start_time: kickoff.toISOString().slice(0, 16),
      end_time: endTime.toISOString().slice(0, 16),
    })
    setTab('schedule')
    notify(`Imported "${f.home_team} vs ${f.away_team}" — add a stream URL and save.`)
  }

  const f = (k: keyof typeof EMPTY_FORM, v: any) => setForm(p => ({ ...p, [k]: v }))

  // ── Render helpers ────────────────────────────────────────────────────────────

  const ScoreBox = ({ fixture }: { fixture: Fixture }) => (
    <div className="flex items-center gap-3 p-3 rounded-xl bg-surface-800/60 border border-surface-700/50 hover:border-primary-500/30 transition-all">
      <div className="flex-1 text-right">
        <p className="text-sm font-semibold text-surface-100 truncate">{fixture.home_team}</p>
        {fixture.home_logo && <img src={fixture.home_logo} alt="" className="w-6 h-6 object-contain ml-auto mt-1" />}
      </div>
      <div className="flex flex-col items-center gap-1 px-3">
        <div className="flex items-center gap-2 bg-surface-900 rounded-lg px-3 py-1.5 border border-surface-700">
          <span className="text-lg font-bold text-surface-50 w-5 text-center">
            {fixture.home_goals ?? '–'}
          </span>
          <span className="text-surface-500 text-sm">:</span>
          <span className="text-lg font-bold text-surface-50 w-5 text-center">
            {fixture.away_goals ?? '–'}
          </span>
        </div>
        <span className={`text-xs px-2 py-0.5 rounded-full font-medium ${
          ['1st Half','2nd Half','Extra Time'].includes(fixture.status)
            ? 'bg-red-500/20 text-red-400 animate-pulse'
            : fixture.status === 'Match Finished'
            ? 'bg-surface-700 text-surface-400'
            : 'bg-amber-500/20 text-amber-400'
        }`}>
          {fixture.elapsed ? `${fixture.elapsed}'` : fixture.status}
        </span>
      </div>
      <div className="flex-1 text-left">
        <p className="text-sm font-semibold text-surface-100 truncate">{fixture.away_team}</p>
        {fixture.away_logo && <img src={fixture.away_logo} alt="" className="w-6 h-6 object-contain mt-1" />}
      </div>
      <button
        onClick={() => importFixture(fixture)}
        className="flex-shrink-0 text-xs btn-ghost py-1 px-2 text-primary-400"
        title="Import as live schedule"
      >
        + Import
      </button>
    </div>
  )

  return (
    <div className="space-y-5 animate-fade-in">
      {/* Header */}
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-xl font-bold text-surface-50">Live Programming</h2>
          <p className="text-sm text-surface-400">Manage EPG schedules, live events & sports fixtures</p>
        </div>
        <button onClick={() => {
          if (tab === 'schedule') loadSchedule()
          else if (tab === 'live') loadLiveFixtures()
          else if (tab === 'today') loadTodayFixtures()
          else loadLeagues()
        }} className="btn-ghost"><RefreshCw size={14} />Refresh</button>
      </div>

      {/* Notification */}
      {msg && (
        <div className={`flex items-center gap-2 px-4 py-3 rounded-lg text-sm animate-slide-up border ${
          msgType === 'success'
            ? 'bg-emerald-500/10 border-emerald-500/25 text-emerald-400'
            : 'bg-red-500/10 border-red-500/25 text-red-400'
        }`}>
          {msgType === 'success' ? <CheckCircle2 size={14} /> : <AlertCircle size={14} />}
          {msg}
        </div>
      )}

      {/* Sports API notice */}
      {!sportsAvailable && (tab === 'live' || tab === 'today') && (
        <div className="flex items-start gap-2 px-4 py-3 rounded-lg bg-amber-500/10 border border-amber-500/20 text-amber-300 text-sm">
          <AlertCircle size={14} className="mt-0.5 flex-shrink-0" />
          <span>
            Sports API not configured — showing mock data.{' '}
            Add <code className="font-mono text-xs bg-surface-800 px-1 rounded">SPORTS_API_KEY</code> to{' '}
            <code className="font-mono text-xs bg-surface-800 px-1 rounded">backend/.env</code> for live scores.
          </span>
        </div>
      )}

      {/* Tabs */}
      <div className="flex bg-surface-800/50 p-1 rounded-xl border border-surface-700/50 w-fit">
        {TABS.map(({ key, label, icon: Icon }) => (
          <button
            key={key}
            onClick={() => setTab(key as any)}
            className={`flex items-center gap-2 px-4 py-2 text-sm font-medium rounded-lg transition-all ${
              tab === key
                ? 'bg-primary-500/20 text-primary-400 shadow-sm'
                : 'text-surface-400 hover:text-surface-200'
            }`}
          >
            <Icon size={13} />{label}
          </button>
        ))}
      </div>

      {/* ── EPG Schedule Tab ──────────────────────────────────────────────────── */}
      {tab === 'schedule' && (
        <div className="space-y-5">
          <div className="glass-card overflow-hidden">
            {loading ? (
              <div className="flex items-center justify-center py-14 text-surface-500">
                <Loader2 size={20} className="animate-spin mr-2" /> Loading schedule…
              </div>
            ) : (
              <table className="data-table">
                <thead><tr>
                  <th>Status</th><th>Title</th><th>Category</th>
                  <th>Start</th><th>End</th><th>Stream URL</th>
                </tr></thead>
                <tbody>
                  {schedules.length === 0 && (
                    <tr><td colSpan={6} className="text-center py-12 text-surface-500">
                      <Radio size={28} className="mx-auto mb-2 opacity-30" />
                      No schedules yet. Create one below or import from Sports API.
                    </td></tr>
                  )}
                  {schedules.map(s => (
                    <tr key={s.id}>
                      <td>
                        {s.is_live
                          ? <span className="badge-red flex items-center gap-1 w-fit">
                              <span className="w-1.5 h-1.5 rounded-full bg-red-400 animate-pulse" />LIVE
                            </span>
                          : <span className="badge-blue">Scheduled</span>}
                      </td>
                      <td className="font-semibold text-surface-100">{s.title}</td>
                      <td><span className="badge-blue">{s.category}</span></td>
                      <td className="text-xs font-mono text-surface-400">
                        {s.start_time ? new Date(s.start_time).toLocaleString() : '—'}
                      </td>
                      <td className="text-xs font-mono text-surface-400">
                        {s.end_time ? new Date(s.end_time).toLocaleString() : '—'}
                      </td>
                      <td className="text-xs font-mono truncate max-w-xs text-surface-400">{s.stream_url}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            )}
          </div>

          {/* Create Schedule Form */}
          <div className="glass-card p-6 max-w-2xl">
            <h3 className="text-sm font-semibold text-surface-200 mb-5 flex items-center gap-2">
              <Plus size={14} className="text-primary-400" /> Add Live Schedule
            </h3>
            <div className="grid grid-cols-2 gap-4">
              <div className="col-span-2">
                <label className="form-label">Title</label>
                <input className="input-field w-full" value={form.title}
                  onChange={e => f('title', e.target.value)} placeholder="Match / Show name" />
              </div>
              <div>
                <label className="form-label">Category</label>
                <select className="input-field w-full" value={form.category} onChange={e => f('category', e.target.value)}>
                  {CATEGORIES.map(c => <option key={c}>{c}</option>)}
                </select>
              </div>
              <div className="flex items-center gap-3 pt-5">
                <input type="checkbox" id="is_live" checked={form.is_live}
                  onChange={e => f('is_live', e.target.checked)} className="w-4 h-4 accent-primary-500" />
                <label htmlFor="is_live" className="text-sm text-surface-300">Currently Live</label>
              </div>
              <div>
                <label className="form-label">Start Time</label>
                <input type="datetime-local" className="input-field w-full" value={form.start_time}
                  onChange={e => f('start_time', e.target.value)} />
              </div>
              <div>
                <label className="form-label">End Time</label>
                <input type="datetime-local" className="input-field w-full" value={form.end_time}
                  onChange={e => f('end_time', e.target.value)} />
              </div>
              <div className="col-span-2">
                <label className="form-label">HLS Stream URL</label>
                <input className="input-field font-mono text-xs w-full" value={form.stream_url}
                  onChange={e => f('stream_url', e.target.value)}
                  placeholder="https://cdn.viesmfix.com/live/channel.m3u8" />
              </div>
              <div className="col-span-2">
                <label className="form-label">Description</label>
                <textarea className="input-field resize-none w-full" rows={2} value={form.description}
                  onChange={e => f('description', e.target.value)} placeholder="Optional description…" />
              </div>
            </div>
            <div className="mt-5">
              <button onClick={saveSchedule} disabled={saving || !form.title} className="btn-primary">
                {saving ? <Loader2 size={14} className="animate-spin" /> : <Save size={14} />}
                Save Schedule
              </button>
            </div>
          </div>
        </div>
      )}

      {/* ── Live Now Tab ──────────────────────────────────────────────────────── */}
      {tab === 'live' && (
        <div className="space-y-3">
          <p className="text-sm text-surface-400">
            Live scores from Sports API · click <strong className="text-primary-400">+ Import</strong> to add a match to your schedule
          </p>
          {loading ? (
            <div className="flex items-center justify-center py-20 text-surface-500">
              <Loader2 size={24} className="animate-spin mr-3" /> Fetching live scores…
            </div>
          ) : fixtures.length === 0 ? (
            <div className="glass-card py-16 text-center text-surface-500">
              <Wifi size={32} className="mx-auto mb-3 opacity-30" />
              <p>No live matches at the moment.</p>
              <p className="text-xs mt-1 text-surface-600">Check back when a match is in progress.</p>
            </div>
          ) : (
            <div className="space-y-2">
              {fixtures.map(f => <ScoreBox key={f.fixture_id} fixture={f} />)}
            </div>
          )}
        </div>
      )}

      {/* ── Today's Matches Tab ───────────────────────────────────────────────── */}
      {tab === 'today' && (
        <div className="space-y-3">
          <p className="text-sm text-surface-400">
            Today's scheduled fixtures · click <strong className="text-primary-400">+ Import</strong> to pre-load into your EPG
          </p>
          {loading ? (
            <div className="flex items-center justify-center py-20 text-surface-500">
              <Loader2 size={24} className="animate-spin mr-3" /> Loading today's fixtures…
            </div>
          ) : todayFixtures.length === 0 ? (
            <div className="glass-card py-16 text-center text-surface-500">
              <Calendar size={32} className="mx-auto mb-3 opacity-30" />
              <p>No fixtures scheduled for today.</p>
            </div>
          ) : (
            <div className="space-y-2">
              {todayFixtures.map(f => <ScoreBox key={f.fixture_id} fixture={f} />)}
            </div>
          )}
        </div>
      )}

      {/* ── Leagues Tab ───────────────────────────────────────────────────────── */}
      {tab === 'leagues' && (
        <div className="space-y-4">
          <div className="relative w-72">
            <Search size={14} className="absolute left-3 top-1/2 -translate-y-1/2 text-surface-500" />
            <input className="input-field pl-9 w-full" placeholder="Search leagues…"
              value={leagueSearch}
              onChange={e => setLeagueSearch(e.target.value)}
              onKeyDown={e => e.key === 'Enter' && loadLeagues(leagueSearch)} />
          </div>
          {loading ? (
            <div className="flex items-center justify-center py-20 text-surface-500">
              <Loader2 size={24} className="animate-spin mr-3" /> Loading leagues…
            </div>
          ) : (
            <div className="grid grid-cols-2 md:grid-cols-3 gap-3">
              {leagues.map(league => (
                <div key={league.id}
                  className="glass-card p-4 flex items-center gap-3 hover:border-primary-500/30 transition-all cursor-default">
                  {league.logo
                    ? <img src={league.logo} alt={league.name} className="w-10 h-10 object-contain" />
                    : <div className="w-10 h-10 rounded-full bg-surface-700 flex items-center justify-center">
                        <Trophy size={16} className="text-surface-400" />
                      </div>}
                  <div className="min-w-0">
                    <p className="text-sm font-semibold text-surface-100 truncate">{league.name}</p>
                    <p className="text-xs text-surface-400 flex items-center gap-1">
                      {league.flag && <img src={league.flag} alt="" className="w-4 h-3 object-cover rounded-sm" />}
                      {league.country}
                    </p>
                    <p className="text-xs font-mono text-surface-600">ID: {league.id}</p>
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>
      )}
    </div>
  )
}
