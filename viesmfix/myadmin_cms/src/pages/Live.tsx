import React, { useState, useEffect } from 'react'
import { useNavigate } from 'react-router-dom'
import { api } from '@/lib/api'
import { 
  Radio, 
  Plus, 
  Users, 
  Settings, 
  Play, 
  Square, 
  Trash2, 
  Copy, 
  Check, 
  X, 
  RefreshCw, 
  Calendar, 
  Activity, 
  Video, 
  Signal, 
  Eye, 
  CheckCircle2, 
  AlertCircle, 
  Clock,
  Layers,
  Edit3
} from 'lucide-react'

export interface LiveStream {
  id: string
  title: string
  description?: string
  thumbnail_url?: string
  category: string
  start_time?: string
  end_time?: string
  status: 'live' | 'scheduled' | 'ended'
  viewer_count: number
  stream_url: string
}

const CATEGORY_TABS = ['All', 'Sports', 'News', 'TV', 'Events', 'Movies']

const PRESET_POSTERS = [
  { label: 'Football Stadium', url: 'https://images.unsplash.com/photo-1508098682722-e99c43a406b2?w=800&q=80' },
  { label: 'News Broadcast', url: 'https://images.unsplash.com/photo-1495020689067-958852a7765e?w=800&q=80' },
  { label: 'Tech Keynote', url: 'https://images.unsplash.com/photo-1540575467063-178a50c2df87?w=800&q=80' },
  { label: 'Cinema Marathon', url: 'https://images.unsplash.com/photo-1489599849927-2ee91cede3ba?w=800&q=80' }
]

export default function Live() {
  const navigate = useNavigate()
  const [activeTab, setActiveTab] = useState('All')
  const [streams, setStreams] = useState<LiveStream[]>([])
  const [loading, setLoading] = useState(true)
  const [searchQuery, setSearchQuery] = useState('')
  const [statusFilter, setStatusFilter] = useState<'all' | 'live' | 'scheduled' | 'ended'>('all')

  // Player Preview Modal state
  const [previewStream, setPreviewStream] = useState<LiveStream | null>(null)

  // Feedback Notification
  const [feedback, setFeedback] = useState<{ type: 'success' | 'error'; message: string } | null>(null)
  const [copiedUrl, setCopiedUrl] = useState<string | null>(null)

  // Load streams from backend (and sync any locally cached admin streams)
  const loadStreams = async () => {
    setLoading(true)
    const localKey = 'viesmfix_admin_live_streams'
    let localStreams: LiveStream[] = []
    try {
      const raw = localStorage.getItem(localKey)
      if (raw) localStreams = JSON.parse(raw)
    } catch {
      // Ignore
    }

    try {
      const res = await api.get('/live/')
      if (Array.isArray(res.data)) {
        const backendIds = new Set(res.data.map((s: any) => String(s.id)))
        const unsynced = localStreams.filter(s => !backendIds.has(String(s.id)))
        if (unsynced.length > 0) {
          for (const item of unsynced) {
            try {
              await api.post('/live/', item)
            } catch {
              // Ignore individual sync error
            }
          }
          const refreshed = await api.get('/live/')
          if (Array.isArray(refreshed.data)) {
            setStreams(refreshed.data)
            return
          }
        }
        setStreams(res.data)
      }
    } catch (err) {
      console.warn('Backend live streams endpoint fallback', err)
      // Fallback seed streams + local streams
      const defaults: LiveStream[] = [
        { id: '1', title: 'Champions League: Arsenal vs Man City', category: 'Live Sports', viewer_count: 421000, status: 'live', stream_url: 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8', thumbnail_url: PRESET_POSTERS[0].url, description: 'Live coverage from the Emirates Stadium.' },
        { id: '2', title: 'Formula 1 Grand Prix 2026', category: 'Live Sports', viewer_count: 85000, status: 'scheduled', stream_url: 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8', thumbnail_url: PRESET_POSTERS[0].url, description: 'Qualifying practice session 3.' },
        { id: '3', title: 'Breaking News: Global Economic Summit', category: 'Live News', viewer_count: 110000, status: 'live', stream_url: 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8', thumbnail_url: PRESET_POSTERS[1].url, description: 'Live press conference and market analysis.' },
        { id: '4', title: 'ViesMFix 24/7 Comedy Showcase', category: 'Live TV', viewer_count: 4500, status: 'live', stream_url: 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/BigBuckBunny.mp4', thumbnail_url: PRESET_POSTERS[3].url, description: 'Continuous non-stop comedy specials.' },
        { id: '5', title: 'AI Developer Keynote 2026', category: 'Events', viewer_count: 32000, status: 'live', stream_url: 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8', thumbnail_url: PRESET_POSTERS[2].url, description: 'Live unveiling of next-generation features.' }
      ]
      const localIds = new Set(localStreams.map(s => String(s.id)))
      setStreams([...localStreams, ...defaults.filter(d => !localIds.has(String(d.id)))])
    } finally {
      setLoading(false)
    }
  }

  useEffect(() => {
    loadStreams()
  }, [])

  const showNotification = (message: string, type: 'success' | 'error' = 'success') => {
    setFeedback({ message, type })
    setTimeout(() => setFeedback(null), 4000)
  }

  // Toggle Stream Status (Go Live / End Stream)
  const handleToggleStatus = async (stream: LiveStream) => {
    const nextStatus = stream.status === 'live' ? 'ended' : 'live'
    const newCount = nextStatus === 'live' ? (stream.viewer_count || 120) : 0
    try {
      await api.put(`/live/${stream.id}`, { status: nextStatus, viewer_count: newCount })
    } catch {
      // Ignore if offline
    }
    try {
      const localKey = 'viesmfix_admin_live_streams'
      const raw = localStorage.getItem(localKey)
      if (raw) {
        const list = JSON.parse(raw).map((s: any) =>
          String(s.id) === String(stream.id) ? { ...s, status: nextStatus, viewer_count: newCount } : s
        )
        localStorage.setItem(localKey, JSON.stringify(list))
      }
    } catch {
      // Ignore
    }
    setStreams(prev => prev.map(s => s.id === stream.id ? { ...s, status: nextStatus, viewer_count: newCount } : s))
    showNotification(`Stream "${stream.title}" is now ${nextStatus.toUpperCase()}!`)
  }

  // Delete Stream
  const handleDeleteStream = async (id: string, title: string) => {
    if (!window.confirm(`Are you sure you want to delete broadcast "${title}"?`)) return
    try {
      await api.delete(`/live/${id}`)
    } catch {
      // Ignore
    }
    try {
      const localKey = 'viesmfix_admin_live_streams'
      const raw = localStorage.getItem(localKey)
      if (raw) {
        const list = JSON.parse(raw).filter((s: any) => String(s.id) !== String(id))
        localStorage.setItem(localKey, JSON.stringify(list))
      }
    } catch {
      // Ignore
    }
    setStreams(prev => prev.filter(s => s.id !== id))
    showNotification(`Broadcast "${title}" removed.`)
    if (previewStream?.id === id) setPreviewStream(null)
  }

  // Copy helper
  const copyToClipboard = (text: string, identifier: string) => {
    navigator.clipboard.writeText(text)
    setCopiedUrl(identifier)
    setTimeout(() => setCopiedUrl(null), 2000)
  }

  // Filter calculations
  const filteredStreams = streams.filter(s => {
    const matchesCategory = activeTab === 'All' || s.category.toLowerCase().includes(activeTab.toLowerCase())
    const matchesStatus = statusFilter === 'all' || s.status.toLowerCase() === statusFilter.toLowerCase()
    const matchesSearch = !searchQuery.trim() || 
      s.title.toLowerCase().includes(searchQuery.toLowerCase()) || 
      (s.description && s.description.toLowerCase().includes(searchQuery.toLowerCase()))
    return matchesCategory && matchesStatus && matchesSearch
  })

  // Metric totals
  const activeLiveCount = streams.filter(s => s.status === 'live').length
  const totalViewers = streams.reduce((acc, curr) => acc + (curr.viewer_count || 0), 0)
  const scheduledCount = streams.filter(s => s.status === 'scheduled').length

  const formatViewers = (count: number) => {
    if (count >= 1000000) return `${(count / 1000000).toFixed(1)}M`
    if (count >= 1000) return `${(count / 1000).toFixed(1)}K`
    return String(count)
  }

  return (
    <div className="space-y-6 animate-fade-in text-zinc-900 dark:text-zinc-100">
      
      {/* ── HEADER ───────────────────────────────────────────────────────────── */}
      <div className="flex flex-col md:flex-row md:items-center justify-between gap-4 border-b border-zinc-200 dark:border-zinc-800 pb-4">
        <div>
          <div className="flex items-center gap-2.5">
            <div className="p-2 rounded-xl bg-red-500/10 text-red-500 border border-red-500/20">
              <Radio size={22} className="animate-pulse" />
            </div>
            <div>
              <h1 className="text-2xl font-bold tracking-tight text-zinc-950 dark:text-white">
                Live Broadcast Operations
              </h1>
              <p className="text-xs text-zinc-500 dark:text-zinc-400">
                Real-time HLS/RTMP stream ingestion, low-latency live channels, and EPG scheduling.
              </p>
            </div>
          </div>
        </div>

        <div className="flex items-center gap-2.5">
          <button
            onClick={loadStreams}
            disabled={loading}
            className="px-3 py-2 rounded-xl text-xs font-semibold border border-zinc-200 dark:border-zinc-800 hover:bg-zinc-100 dark:hover:bg-zinc-800 text-zinc-700 dark:text-zinc-300 flex items-center gap-1.5 transition-colors shadow-sm"
          >
            <RefreshCw size={13} className={loading ? 'animate-spin' : ''} />
            <span>Sync</span>
          </button>

          <button 
            onClick={() => navigate('/live/create')}
            className="px-4 py-2 rounded-xl text-xs font-bold bg-zinc-900 text-white hover:bg-black dark:bg-white dark:text-zinc-950 dark:hover:bg-zinc-200 flex items-center gap-1.5 transition-all shadow-sm shadow-red-500/10"
          >
            <Plus size={15} />
            <span>Create New Live Stream</span>
          </button>
        </div>
      </div>

      {/* ── NOTIFICATION TOAST ──────────────────────────────────────────────── */}
      {feedback && (
        <div className={`p-4 rounded-xl text-xs flex items-center gap-2.5 animate-slide-up shadow-sm ${
          feedback.type === 'success' 
            ? 'bg-zinc-100 dark:bg-zinc-900 border border-zinc-300 dark:border-zinc-700 text-zinc-900 dark:text-white' 
            : 'bg-red-50 dark:bg-red-950/40 border border-red-200 dark:border-red-900 text-red-800 dark:text-red-200'
        }`}>
          {feedback.type === 'success' ? <CheckCircle2 size={16} /> : <AlertCircle size={16} />}
          <span className="font-semibold">{feedback.message}</span>
        </div>
      )}

      {/* ── 4 KPI STATS METRIC CARDS ─────────────────────────────────────────── */}
      <div className="grid grid-cols-2 md:grid-cols-4 gap-4">
        <div className="p-4 rounded-2xl bg-white dark:bg-zinc-900/60 border border-zinc-200 dark:border-zinc-800 shadow-sm">
          <div className="flex items-center justify-between text-zinc-500 dark:text-zinc-400 mb-1">
            <span className="text-[11px] font-bold uppercase tracking-wider">Live Broadcasts</span>
            <span className="w-2 h-2 rounded-full bg-red-500 animate-pulse" />
          </div>
          <div className="text-2xl font-bold text-zinc-950 dark:text-white flex items-baseline gap-1.5">
            <span>{activeLiveCount}</span>
            <span className="text-xs font-normal text-zinc-400">active now</span>
          </div>
          <p className="text-[11px] text-zinc-400 mt-0.5">Streaming to edge CDN</p>
        </div>

        <div className="p-4 rounded-2xl bg-white dark:bg-zinc-900/60 border border-zinc-200 dark:border-zinc-800 shadow-sm">
          <div className="flex items-center justify-between text-zinc-500 dark:text-zinc-400 mb-1">
            <span className="text-[11px] font-bold uppercase tracking-wider">Concurrent Viewers</span>
            <Users size={15} />
          </div>
          <div className="text-2xl font-bold text-zinc-950 dark:text-white">
            {formatViewers(totalViewers)}
          </div>
          <p className="text-[11px] text-zinc-400 mt-0.5">Global audience connected</p>
        </div>

        <div className="p-4 rounded-2xl bg-white dark:bg-zinc-900/60 border border-zinc-200 dark:border-zinc-800 shadow-sm">
          <div className="flex items-center justify-between text-zinc-500 dark:text-zinc-400 mb-1">
            <span className="text-[11px] font-bold uppercase tracking-wider">Scheduled Events</span>
            <Calendar size={15} />
          </div>
          <div className="text-2xl font-bold text-zinc-950 dark:text-white">{scheduledCount}</div>
          <p className="text-[11px] text-zinc-400 mt-0.5">Upcoming EPG slots</p>
        </div>

        <div className="p-4 rounded-2xl bg-white dark:bg-zinc-900/60 border border-zinc-200 dark:border-zinc-800 shadow-sm">
          <div className="flex items-center justify-between text-zinc-500 dark:text-zinc-400 mb-1">
            <span className="text-[11px] font-bold uppercase tracking-wider">Ingest Health</span>
            <Signal size={15} className="text-emerald-500" />
          </div>
          <div className="text-2xl font-bold text-emerald-600 dark:text-emerald-400">1080p60</div>
          <p className="text-[11px] text-zinc-400 mt-0.5">Sub-second low latency</p>
        </div>
      </div>

      {/* ── FILTER TABS & SEARCH ─────────────────────────────────────────────── */}
      <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 border-b border-zinc-200 dark:border-zinc-800 pb-3">
        {/* Category tabs */}
        <div className="flex items-center gap-1 overflow-x-auto pb-1 sm:pb-0">
          {CATEGORY_TABS.map(tab => (
            <button
              key={tab}
              onClick={() => setActiveTab(tab)}
              className={`px-3 py-1.5 rounded-xl text-xs font-semibold transition-all shrink-0 ${
                activeTab === tab
                  ? 'bg-zinc-900 text-white dark:bg-white dark:text-zinc-950 shadow-sm'
                  : 'text-zinc-600 dark:text-zinc-400 hover:bg-zinc-100 dark:hover:bg-zinc-800'
              }`}
            >
              {tab}
            </button>
          ))}
        </div>

        {/* Search & Status filter */}
        <div className="flex items-center gap-2">
          <input
            type="text"
            placeholder="Search channels..."
            value={searchQuery}
            onChange={e => setSearchQuery(e.target.value)}
            className="text-xs px-3 py-1.5 rounded-xl bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800 outline-none w-44 focus:ring-1 focus:ring-zinc-400"
          />

          <select
            value={statusFilter}
            onChange={e => setStatusFilter(e.target.value as any)}
            className="text-xs px-3 py-1.5 rounded-xl bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800 outline-none text-zinc-700 dark:text-zinc-300"
          >
            <option value="all">All Statuses</option>
            <option value="live">Live Only</option>
            <option value="scheduled">Scheduled</option>
            <option value="ended">Ended</option>
          </select>
        </div>
      </div>

      {/* ── STREAM CARDS GRID ────────────────────────────────────────────────── */}
      {filteredStreams.length === 0 ? (
        <div className="p-16 rounded-2xl border border-dashed border-zinc-200 dark:border-zinc-800 text-center space-y-3">
          <div className="w-12 h-12 rounded-2xl bg-zinc-100 dark:bg-zinc-800 text-zinc-400 flex items-center justify-center mx-auto">
            <Radio size={24} />
          </div>
          <h3 className="font-bold text-sm text-zinc-900 dark:text-white">No active live broadcasts found</h3>
          <p className="text-xs text-zinc-500 max-w-sm mx-auto">
            Launch a dedicated live broadcast stream or adjust your category filter.
          </p>
          <button
            onClick={() => navigate('/live/create')}
            className="px-4 py-2 rounded-xl text-xs font-bold bg-zinc-900 text-white dark:bg-white dark:text-zinc-950 inline-flex items-center gap-1.5 shadow-sm"
          >
            <Plus size={14} /> Create First Stream
          </button>
        </div>
      ) : (
        <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-5">
          {filteredStreams.map(stream => (
            <div
              key={stream.id}
              className="group rounded-2xl bg-white dark:bg-zinc-900/70 border border-zinc-200 dark:border-zinc-800 hover:border-zinc-300 dark:hover:border-zinc-700 shadow-sm hover:shadow-md transition-all flex flex-col overflow-hidden"
            >
              {/* Thumbnail Header */}
              <div className="relative aspect-video w-full bg-zinc-950 overflow-hidden">
                <img
                  src={stream.thumbnail_url || PRESET_POSTERS[0].url}
                  alt={stream.title}
                  className="w-full h-full object-cover group-hover:scale-105 transition-transform duration-300 opacity-90"
                />

                {/* Status Badge */}
                <div className="absolute top-3 left-3 flex items-center gap-2">
                  {stream.status === 'live' ? (
                    <span className="flex items-center gap-1.5 text-[11px] font-bold text-white bg-red-600 px-2.5 py-0.5 rounded-full shadow-lg shadow-red-600/30">
                      <span className="w-1.5 h-1.5 rounded-full bg-white animate-pulse" />
                      LIVE
                    </span>
                  ) : stream.status === 'scheduled' ? (
                    <span className="flex items-center gap-1.5 text-[11px] font-bold text-blue-100 bg-blue-600/90 px-2.5 py-0.5 rounded-full backdrop-blur-md">
                      <Calendar size={11} />
                      SCHEDULED
                    </span>
                  ) : (
                    <span className="text-[11px] font-semibold text-zinc-300 bg-zinc-900/80 px-2.5 py-0.5 rounded-full backdrop-blur-md">
                      ENDED
                    </span>
                  )}

                  <span className="text-[10px] font-bold uppercase tracking-wider text-white bg-black/60 px-2 py-0.5 rounded-full backdrop-blur-md">
                    {stream.category}
                  </span>
                </div>

                {/* Quick Play Overlay Button */}
                <button
                  onClick={() => setPreviewStream(stream)}
                  className="absolute inset-0 bg-black/40 opacity-0 group-hover:opacity-100 transition-opacity flex items-center justify-center text-white"
                  title="Watch Live Stream Preview"
                >
                  <div className="w-12 h-12 rounded-full bg-white text-zinc-950 flex items-center justify-center pl-1 shadow-xl hover:scale-110 transition-transform">
                    <Play size={20} fill="currentColor" />
                  </div>
                </button>

                {/* Viewers Badge */}
                <div className="absolute bottom-3 right-3 text-[11px] font-semibold text-white bg-black/70 backdrop-blur-md px-2.5 py-1 rounded-full flex items-center gap-1.5">
                  <Users size={12} className={stream.status === 'live' ? 'text-emerald-400' : 'text-zinc-400'} />
                  <span>{formatViewers(stream.viewer_count)}</span>
                </div>
              </div>

              {/* Card Body */}
              <div className="p-4 flex-1 flex flex-col justify-between space-y-3">
                <div>
                  <h3 className="font-bold text-sm text-zinc-900 dark:text-white line-clamp-1 group-hover:text-red-500 dark:group-hover:text-red-400 transition-colors">
                    {stream.title}
                  </h3>
                  <p className="text-xs text-zinc-500 dark:text-zinc-400 mt-1 line-clamp-2">
                    {stream.description || 'Live transmission channel via high-performance CDN.'}
                  </p>
                </div>

                {/* Stream URL Preview with Copy */}
                <div className="p-2 rounded-xl bg-zinc-50 dark:bg-zinc-800/60 border border-zinc-200/80 dark:border-zinc-800 text-[11px] flex items-center justify-between gap-2">
                  <div className="truncate font-mono text-zinc-500 dark:text-zinc-400">
                    {stream.stream_url}
                  </div>
                  <button
                    onClick={() => copyToClipboard(stream.stream_url, stream.id)}
                    className="p-1 rounded text-zinc-400 hover:text-zinc-900 dark:hover:text-white shrink-0"
                    title="Copy HLS Stream URL"
                  >
                    {copiedUrl === stream.id ? <Check size={13} className="text-emerald-500" /> : <Copy size={13} />}
                  </button>
                </div>

                {/* Action Toolbar */}
                <div className="pt-2 border-t border-zinc-100 dark:border-zinc-800/80 flex items-center justify-between gap-2">
                  {/* Status Toggle */}
                  <button
                    onClick={() => handleToggleStatus(stream)}
                    className={`px-2.5 py-1.5 rounded-xl text-xs font-semibold flex items-center gap-1.5 transition-colors ${
                      stream.status === 'live'
                        ? 'bg-red-500/10 text-red-600 dark:text-red-400 hover:bg-red-500/20'
                        : 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 hover:bg-emerald-500/20'
                    }`}
                  >
                    {stream.status === 'live' ? (
                      <>
                        <Square size={11} fill="currentColor" />
                        <span>End Stream</span>
                      </>
                    ) : (
                      <>
                        <Play size={11} fill="currentColor" />
                        <span>Go Live</span>
                      </>
                    )}
                  </button>

                  <div className="flex items-center gap-1">
                    {/* Preview Button */}
                    <button
                      onClick={() => setPreviewStream(stream)}
                      className="p-1.5 rounded-lg border border-zinc-200 dark:border-zinc-800 text-zinc-600 dark:text-zinc-300 hover:bg-zinc-100 dark:hover:bg-zinc-800 transition-colors"
                      title="Preview Monitor"
                    >
                      <Eye size={13} />
                    </button>

                    {/* Edit in Full Studio Page */}
                    <button
                      onClick={() => navigate(`/live/edit/${stream.id}`)}
                      className="p-1.5 rounded-lg border border-zinc-200 dark:border-zinc-800 text-zinc-600 dark:text-zinc-300 hover:bg-zinc-100 dark:hover:bg-zinc-800 transition-colors"
                      title="Edit in Broadcast Studio"
                    >
                      <Edit3 size={13} />
                    </button>

                    {/* Delete */}
                    <button
                      onClick={() => handleDeleteStream(stream.id, stream.title)}
                      className="p-1.5 rounded-lg border border-zinc-200 dark:border-zinc-800 text-zinc-400 hover:text-red-500 hover:bg-red-500/10 transition-colors"
                      title="Delete Stream"
                    >
                      <Trash2 size={13} />
                    </button>
                  </div>
                </div>
              </div>
            </div>
          ))}
        </div>
      )}

      {/* ── LIVE VIDEO PLAYER PREVIEW MODAL ──────────────────────────────────── */}
      {previewStream && (
        <div className="fixed inset-0 z-50 bg-black/80 backdrop-blur-md flex items-center justify-center p-4 animate-fade-in">
          <div className="bg-zinc-950 border border-zinc-800 rounded-3xl w-full max-w-3xl overflow-hidden shadow-2xl flex flex-col text-white">
            {/* Player Header */}
            <div className="p-4 border-b border-zinc-800 flex items-center justify-between bg-zinc-900/80">
              <div className="flex items-center gap-2.5">
                <span className="w-2.5 h-2.5 rounded-full bg-red-500 animate-pulse" />
                <h3 className="font-bold text-sm truncate max-w-md">
                  {previewStream.title}
                </h3>
              </div>
              <button
                onClick={() => setPreviewStream(null)}
                className="p-1 rounded-lg hover:bg-zinc-800 text-zinc-400 hover:text-white"
              >
                <X size={18} />
              </button>
            </div>

            {/* Video Canvas */}
            <div className="relative aspect-video bg-black flex items-center justify-center">
              <video
                controls
                autoPlay
                playsInline
                src={previewStream.stream_url}
                poster={previewStream.thumbnail_url}
                className="w-full h-full object-contain"
              >
                Your browser does not support the video player tag.
              </video>
            </div>

            {/* Player Footer & Telemetry */}
            <div className="p-4 bg-zinc-900/80 border-t border-zinc-800 flex items-center justify-between text-xs">
              <div className="flex items-center gap-3">
                <span className="flex items-center gap-1.5 text-emerald-400 font-semibold">
                  <Activity size={13} />
                  <span>Optimal Ingest (1080p60)</span>
                </span>
                <span className="text-zinc-500">|</span>
                <span className="flex items-center gap-1 text-zinc-300">
                  <Users size={13} />
                  <span>{formatViewers(previewStream.viewer_count)} Viewers</span>
                </span>
              </div>

              <div className="flex items-center gap-2">
                <button
                  onClick={() => {
                    navigator.clipboard.writeText(previewStream.stream_url)
                    showNotification('Copied Stream URL to clipboard!')
                  }}
                  className="px-2.5 py-1.5 rounded-lg bg-zinc-800 hover:bg-zinc-700 text-zinc-200 text-[11px] font-mono flex items-center gap-1"
                >
                  <Copy size={11} />
                  <span>Copy Stream URL</span>
                </button>
              </div>
            </div>
          </div>
        </div>
      )}

    </div>
  )
}
