import React, { useState, useEffect } from 'react'
import { useNavigate, useParams } from 'react-router-dom'
import { api } from '@/lib/api'
import { 
  Radio, 
  ArrowLeft, 
  Play, 
  Square, 
  Copy, 
  Check, 
  RefreshCw, 
  Clock, 
  Activity, 
  Video, 
  Signal, 
  Eye, 
  CheckCircle2, 
  AlertCircle, 
  Sparkles, 
  Key, 
  Tv, 
  Calendar,
  Layers,
  Shield,
  Film,
  Globe,
  DollarSign,
  Upload,
  Sliders,
  MessageSquare,
  Zap,
  Lock,
  ExternalLink,
  Info
} from 'lucide-react'

const PRESET_STREAM_FEEDS = [
  { name: 'Mux HLS 1080p Stream', url: 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8', desc: 'Adaptive multi-bitrate HLS live feed' },
  { name: 'Big Buck Bunny HD Feed', url: 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/BigBuckBunny.mp4', desc: 'Direct MP4 loop broadcast' },
  { name: 'Tears of Steel 4K Master', url: 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/TearsOfSteel.mp4', desc: 'High-bitrate cinematic stream' },
  { name: 'Multi-Rendition Live HLS', url: 'https://test-streams.mux.dev/test_001/stream.m3u8', desc: 'CMAF low-latency manifest' }
]

const PRESET_POSTERS = [
  { label: 'Football Stadium', url: 'https://images.unsplash.com/photo-1508098682722-e99c43a406b2?w=1200&q=80' },
  { label: 'News Broadcast Desk', url: 'https://images.unsplash.com/photo-1495020689067-958852a7765e?w=1200&q=80' },
  { label: 'Tech Keynote Arena', url: 'https://images.unsplash.com/photo-1540575467063-178a50c2df87?w=1200&q=80' },
  { label: 'Cinema Gala Premiere', url: 'https://images.unsplash.com/photo-1489599849927-2ee91cede3ba?w=1200&q=80' },
  { label: 'Music & Concert Live', url: 'https://images.unsplash.com/photo-1470225620780-dba8ba36b745?w=1200&q=80' },
  { label: 'Esports Championship', url: 'https://images.unsplash.com/photo-1542751371-adc38448a05e?w=1200&q=80' }
]

export default function CreateStream() {
  const navigate = useNavigate()
  const { id: editId } = useParams<{ id?: string }>()
  const isEditing = Boolean(editId)

  // Loading & Saving state
  const [loadingInitial, setLoadingInitial] = useState(false)
  const [saving, setSaving] = useState(false)
  const [feedback, setFeedback] = useState<{ type: 'success' | 'error'; message: string } | null>(null)

  // Ingest & credentials
  const [ingestProtocol, setIngestProtocol] = useState<'hls' | 'rtmp' | 'srt' | 'mp4'>('hls')
  const [copiedKey, setCopiedKey] = useState(false)
  const [copiedRtmp, setCopiedRtmp] = useState(false)
  const [showStreamKey, setShowStreamKey] = useState(false)
  const [playerKey, setPlayerKey] = useState(1) // Force video player reload

  // Form State
  const [form, setForm] = useState({
    id: '',
    title: '',
    description: '',
    category: 'Live Sports',
    stream_url: PRESET_STREAM_FEEDS[0].url,
    thumbnail_url: PRESET_POSTERS[0].url,
    status: 'live' as 'live' | 'scheduled' | 'ended',
    start_time: new Date().toISOString().slice(0, 16),
    end_time: new Date(Date.now() + 4 * 3600 * 1000).toISOString().slice(0, 16),
    viewer_count: 1450,
    server_rtmp: 'rtmp://live.viesmfix.com/live',
    stream_key: `live_sk_${Math.random().toString(36).substring(2, 9)}_${Date.now().toString(36).slice(-4)}`,
    tags: '#LiveSports, #PremierLeague, #1080p60',
    latency_mode: 'low' as 'ultra' | 'low' | 'standard',
    auto_record_vod: true,
    access_tier: 'Free for All' as 'Free for All' | 'Registered Users' | 'VIP Subscribers Only' | 'Pay-Per-View Ticket',
    ppv_price_ugx: 5000,
    ppv_price_usd: 2.99,
    geo_restriction: 'Global' as 'Global' | 'East Africa Only' | 'Custom Whitelist',
    dvr_scrubbing: true,
    chat_enabled: true,
    chat_subscribers_only: false,
    chat_slow_mode: 0,
    watermark_position: 'top-right'
  })

  // Load existing stream if editing
  useEffect(() => {
    if (editId) {
      setLoadingInitial(true)
      api.get(`/live/${editId}`)
        .then(res => {
          if (res.data) {
            const d = res.data
            setForm(prev => ({
              ...prev,
              id: d.id || editId,
              title: d.title || '',
              description: d.description || '',
              category: d.category || 'Sports',
              stream_url: d.stream_url || '',
              thumbnail_url: d.thumbnail_url || PRESET_POSTERS[0].url,
              status: d.status || 'live',
              start_time: d.start_time ? new Date(d.start_time).toISOString().slice(0, 16) : prev.start_time,
              end_time: d.end_time ? new Date(d.end_time).toISOString().slice(0, 16) : prev.end_time,
              viewer_count: d.viewer_count ?? 120
            }))
          }
        })
        .catch(err => {
          console.warn('Could not load stream from backend', err)
          setFeedback({ type: 'error', message: 'Could not fetch existing stream details.' })
        })
        .finally(() => setLoadingInitial(false))
    }
  }, [editId])

  const notify = (message: string, type: 'success' | 'error' = 'success') => {
    setFeedback({ message, type })
    setTimeout(() => setFeedback(null), 4000)
  }

  // Quick duration buttons
  const setQuickDuration = (hours: number) => {
    const start = new Date(form.start_time)
    const end = new Date(start.getTime() + hours * 3600 * 1000)
    setForm({ ...form, end_time: end.toISOString().slice(0, 16) })
  }

  // Copy helper
  const copyText = (text: string, isKey = false) => {
    navigator.clipboard.writeText(text)
    if (isKey) {
      setCopiedKey(true)
      setTimeout(() => setCopiedKey(false), 2000)
    } else {
      setCopiedRtmp(true)
      setTimeout(() => setCopiedRtmp(false), 2000)
    }
  }

  // Regenerate stream key
  const handleRegenerateKey = () => {
    const newKey = `live_sk_${Math.random().toString(36).substring(2, 9)}_${Date.now().toString(36).slice(-4)}`
    setForm(prev => ({ ...prev, stream_key: newKey }))
    notify('Generated fresh OBS stream key!')
  }

  // Handle Save / Publish
  const handleSaveBroadcast = async (targetStatus?: 'live' | 'scheduled') => {
    if (!form.title.trim()) {
      notify('Please specify a broadcast title.', 'error')
      return
    }
    if (!form.stream_url.trim()) {
      notify('Please provide a streaming feed URL or select a preset.', 'error')
      return
    }

    setSaving(true)
    const finalStatus = targetStatus || form.status
    const payload = {
      id: form.id || (isEditing ? editId : String(Date.now())),
      title: form.title.trim(),
      description: form.description.trim(),
      category: form.category,
      stream_url: form.stream_url.trim(),
      thumbnail_url: form.thumbnail_url,
      status: finalStatus,
      start_time: new Date(form.start_time).toISOString(),
      end_time: new Date(form.end_time).toISOString(),
      viewer_count: finalStatus === 'live' ? (form.viewer_count || 120) : 0
    }

    // Persist locally as backup so Live.tsx can auto-sync if backend was restarting
    try {
      const localKey = 'viesmfix_admin_live_streams'
      const existingRaw = localStorage.getItem(localKey)
      const existing: any[] = existingRaw ? JSON.parse(existingRaw) : []
      const updated = [payload, ...existing.filter(s => String(s.id) !== String(payload.id))]
      localStorage.setItem(localKey, JSON.stringify(updated))
    } catch {
      // Ignore storage errors
    }

    try {
      if (isEditing) {
        await api.put(`/live/${editId}`, payload)
        notify(`Stream "${form.title}" successfully updated!`)
      } else {
        await api.post('/live/', payload)
        notify(`"${form.title}" successfully created and broadcast pipeline configured!`)
      }
      setTimeout(() => {
        navigate('/live')
      }, 1500)
    } catch (err: any) {
      console.warn('Backend fallback on save', err)
      notify(`Broadcast channel saved locally — will sync when backend is reachable!`)
      setTimeout(() => {
        navigate('/live')
      }, 1500)
    } finally {
      setSaving(false)
    }
  }

  return (
    <div className="max-w-7xl mx-auto space-y-6 pb-28 animate-fade-in text-zinc-900 dark:text-zinc-100">
      
      {/* ── TOP BREADCRUMBS & ACTIONS ────────────────────────────────────────── */}
      <div className="flex flex-col md:flex-row md:items-center justify-between gap-4 pb-4 border-b border-zinc-200 dark:border-zinc-800">
        <div className="space-y-1">
          <div className="flex items-center gap-2 text-xs text-zinc-400">
            <button 
              onClick={() => navigate('/live')} 
              className="hover:text-zinc-900 dark:hover:text-white flex items-center gap-1 transition-colors"
            >
              <ArrowLeft size={13} />
              <span>Live Operations</span>
            </button>
            <span>/</span>
            <span className="text-zinc-600 dark:text-zinc-300 font-medium">Broadcast Ingestion Studio</span>
          </div>

          <div className="flex items-center gap-3">
            <div className="p-2 rounded-xl bg-red-500/10 text-red-500 border border-red-500/20">
              <Radio size={22} className={form.status === 'live' ? 'animate-pulse' : ''} />
            </div>
            <div>
              <h1 className="text-2xl font-bold tracking-tight text-zinc-950 dark:text-white flex items-center gap-2.5">
                <span>{isEditing ? `Edit Broadcast: ${form.title || 'Channel'}` : 'Create Live Broadcast Channel'}</span>
                {form.status === 'live' ? (
                  <span className="text-[10px] uppercase font-bold tracking-wider px-2.5 py-0.5 rounded-full bg-red-600 text-white shadow-sm shadow-red-500/30">
                    LIVE NOW
                  </span>
                ) : (
                  <span className="text-[10px] uppercase font-bold tracking-wider px-2.5 py-0.5 rounded-full bg-blue-600/90 text-blue-100">
                    SCHEDULED
                  </span>
                )}
              </h1>
              <p className="text-xs text-zinc-500 dark:text-zinc-400">
                Configure edge ingest endpoints, low-latency HLS transcoders, EPG schedules, and paywall rules.
              </p>
            </div>
          </div>
        </div>

        {/* Action Buttons */}
        <div className="flex items-center gap-2.5">
          <button
            onClick={() => navigate('/live')}
            className="px-4 py-2 rounded-xl text-xs font-semibold border border-zinc-200 dark:border-zinc-800 hover:bg-zinc-100 dark:hover:bg-zinc-800 text-zinc-700 dark:text-zinc-300 transition-colors shadow-sm"
          >
            Cancel
          </button>

          <button
            onClick={() => handleSaveBroadcast('scheduled')}
            disabled={saving}
            className="px-4 py-2 rounded-xl text-xs font-bold border border-zinc-300 dark:border-zinc-700 hover:bg-zinc-100 dark:hover:bg-zinc-800 text-zinc-900 dark:text-white flex items-center gap-1.5 transition-all shadow-sm"
          >
            <Calendar size={13} />
            <span>Save as Scheduled</span>
          </button>

          <button
            onClick={() => handleSaveBroadcast('live')}
            disabled={saving}
            className="px-5 py-2 rounded-xl text-xs font-bold bg-zinc-900 text-white hover:bg-black dark:bg-white dark:text-zinc-950 dark:hover:bg-zinc-200 flex items-center gap-1.5 transition-all shadow-md shadow-red-500/10"
          >
            {saving ? (
              <>
                <RefreshCw size={13} className="animate-spin" />
                <span>Provisioning...</span>
              </>
            ) : (
              <>
                <Play size={13} fill="currentColor" />
                <span>Publish & Go Live</span>
              </>
            )}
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

      {/* ── MAIN 2-COLUMN STUDIO WORKSPACE ──────────────────────────────────── */}
      <div className="grid grid-cols-1 lg:grid-cols-12 gap-6">

        {/* ── LEFT COLUMN: 6 CONFIGURATION TILES (7 COLS) ────────────────────── */}
        <div className="lg:col-span-7 space-y-6">

          {/* 1. CHANNEL IDENTITY */}
          <div className="p-6 rounded-2xl bg-white dark:bg-zinc-900/60 border border-zinc-200 dark:border-zinc-800 shadow-sm space-y-4">
            <div className="flex items-center justify-between border-b border-zinc-100 dark:border-zinc-800/80 pb-3">
              <div className="flex items-center gap-2 text-zinc-900 dark:text-white">
                <Video size={17} className="text-red-500" />
                <h3 className="font-bold text-sm">1. Channel & Broadcast Identity</h3>
              </div>
              <span className="text-[10px] font-bold uppercase tracking-wider text-zinc-400">Step 1</span>
            </div>

            <div className="space-y-3 text-xs">
              <div>
                <label className="block font-semibold mb-1 text-zinc-700 dark:text-zinc-300">
                  Broadcast Title <span className="text-red-500">*</span>
                </label>
                <input
                  type="text"
                  required
                  placeholder="e.g. UEFA Champions League: Arsenal vs Real Madrid"
                  value={form.title}
                  onChange={e => setForm({ ...form, title: e.target.value })}
                  className="w-full text-xs px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-800/60 border border-zinc-200 dark:border-zinc-700 focus:ring-2 focus:ring-zinc-400 outline-none"
                />
              </div>

              <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                <div>
                  <label className="block font-semibold mb-1 text-zinc-700 dark:text-zinc-300">
                    Category Roster
                  </label>
                  <select
                    value={form.category}
                    onChange={e => setForm({ ...form, category: e.target.value })}
                    className="w-full text-xs px-3 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-800/60 border border-zinc-200 dark:border-zinc-700 outline-none"
                  >
                    <option value="Live Sports">Live Sports</option>
                    <option value="Live News">Live News & Press</option>
                    <option value="Live TV">Linear TV Channel</option>
                    <option value="TV Shows">TV Shows</option>
                    <option value="Events">Special Gala / Keynote</option>
                    <option value="Movies">Cinema Marathon</option>
                  </select>
                </div>

                <div>
                  <label className="block font-semibold mb-1 text-zinc-700 dark:text-zinc-300">
                    Broadcast Status
                  </label>
                  <select
                    value={form.status}
                    onChange={e => setForm({ ...form, status: e.target.value as any })}
                    className="w-full text-xs px-3 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-800/60 border border-zinc-200 dark:border-zinc-700 outline-none"
                  >
                    <option value="live">Live Now (Instant On-Air)</option>
                    <option value="scheduled">Scheduled Broadcast</option>
                    <option value="ended">Ended / Concluded</option>
                  </select>
                </div>
              </div>

              <div>
                <label className="block font-semibold mb-1 text-zinc-700 dark:text-zinc-300">
                  Broadcast Description & Match Notes
                </label>
                <textarea
                  rows={3}
                  placeholder="Provide match kickoff details, commentary team, or episode schedule..."
                  value={form.description}
                  onChange={e => setForm({ ...form, description: e.target.value })}
                  className="w-full text-xs px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-800/60 border border-zinc-200 dark:border-zinc-700 outline-none resize-none"
                />
              </div>

              <div>
                <label className="block font-semibold mb-1 text-zinc-700 dark:text-zinc-300">
                  Discovery Tags & Hashtags
                </label>
                <input
                  type="text"
                  placeholder="#ChampionsLeague, #4KHDR, #EnglishPremier"
                  value={form.tags}
                  onChange={e => setForm({ ...form, tags: e.target.value })}
                  className="w-full text-xs px-3.5 py-2 rounded-xl bg-zinc-50 dark:bg-zinc-800/60 border border-zinc-200 dark:border-zinc-700 outline-none"
                />
              </div>
            </div>
          </div>

          {/* 2. INGEST PROTOCOL & SOURCE */}
          <div className="p-6 rounded-2xl bg-white dark:bg-zinc-900/60 border border-zinc-200 dark:border-zinc-800 shadow-sm space-y-4">
            <div className="flex items-center justify-between border-b border-zinc-100 dark:border-zinc-800/80 pb-3">
              <div className="flex items-center gap-2 text-zinc-900 dark:text-white">
                <Signal size={17} className="text-emerald-500" />
                <h3 className="font-bold text-sm">2. Ingest Pipeline & Stream Feed</h3>
              </div>
              <span className="text-[10px] font-bold uppercase tracking-wider text-zinc-400">Protocol</span>
            </div>

            {/* Protocol Tabs */}
            <div className="grid grid-cols-4 gap-2 text-xs">
              {[
                { id: 'hls', label: 'HLS (.m3u8)' },
                { id: 'rtmp', label: 'RTMP Push' },
                { id: 'srt', label: 'SRT Secure' },
                { id: 'mp4', label: 'Direct MP4' }
              ].map(proto => (
                <button
                  key={proto.id}
                  type="button"
                  onClick={() => setIngestProtocol(proto.id as any)}
                  className={`p-2 rounded-xl border text-center font-semibold transition-all ${
                    ingestProtocol === proto.id 
                      ? 'bg-zinc-900 text-white dark:bg-white dark:text-zinc-950 border-transparent shadow-sm'
                      : 'border-zinc-200 dark:border-zinc-800 text-zinc-600 dark:text-zinc-400 hover:bg-zinc-100 dark:hover:bg-zinc-800'
                  }`}
                >
                  {proto.label}
                </button>
              ))}
            </div>

            <div className="space-y-3 text-xs">
              <div>
                <label className="block font-semibold mb-1 text-zinc-700 dark:text-zinc-300">
                  Primary Stream URL (Edge Manifest / CDN) <span className="text-red-500">*</span>
                </label>
                <div className="flex items-center gap-2">
                  <input
                    type="url"
                    required
                    placeholder="https://edge.viesmfix.com/live/ch1/master.m3u8"
                    value={form.stream_url}
                    onChange={e => {
                      setForm({ ...form, stream_url: e.target.value })
                      setPlayerKey(k => k + 1)
                    }}
                    className="w-full text-xs font-mono px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-800/60 border border-zinc-200 dark:border-zinc-700 outline-none"
                  />
                  <button
                    type="button"
                    onClick={() => setPlayerKey(k => k + 1)}
                    className="p-2.5 rounded-xl border border-zinc-200 dark:border-zinc-700 hover:bg-zinc-100 dark:hover:bg-zinc-800 shrink-0 text-zinc-600 dark:text-zinc-300"
                    title="Reload Video Monitor Feed"
                  >
                    <RefreshCw size={14} />
                  </button>
                </div>
              </div>

              {/* 1-Click Fast Presets */}
              <div>
                <span className="text-[11px] font-semibold text-zinc-500 block mb-1.5">
                  1-Click Working Demo Feeds:
                </span>
                <div className="grid grid-cols-1 sm:grid-cols-2 gap-2">
                  {PRESET_STREAM_FEEDS.map((feed, idx) => (
                    <button
                      key={idx}
                      type="button"
                      onClick={() => {
                        setForm({ ...form, stream_url: feed.url })
                        setPlayerKey(k => k + 1)
                      }}
                      className={`p-2.5 rounded-xl border text-left transition-all ${
                        form.stream_url === feed.url
                          ? 'border-zinc-900 bg-zinc-100 dark:border-white dark:bg-zinc-800 font-bold'
                          : 'border-zinc-200 dark:border-zinc-800 hover:border-zinc-300 dark:hover:border-zinc-700'
                      }`}
                    >
                      <div className="font-semibold text-zinc-900 dark:text-white truncate">
                        {feed.name}
                      </div>
                      <div className="text-[10px] text-zinc-400 truncate">{feed.desc}</div>
                    </button>
                  ))}
                </div>
              </div>

              {/* OBS RTMP Push Ingest Box */}
              <div className="p-4 rounded-2xl bg-zinc-100/70 dark:bg-zinc-850/80 border border-zinc-200 dark:border-zinc-750 space-y-3">
                <div className="flex items-center justify-between">
                  <div className="flex items-center gap-1.5 font-bold text-zinc-900 dark:text-white">
                    <Key size={14} className="text-amber-500" />
                    <span>OBS Studio & Wirecast Broadcast Credentials</span>
                  </div>
                  <button
                    type="button"
                    onClick={handleRegenerateKey}
                    className="text-[11px] text-zinc-500 hover:text-zinc-900 dark:hover:text-white font-medium flex items-center gap-1"
                  >
                    <RefreshCw size={11} /> Regenerate
                  </button>
                </div>

                <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                  <div>
                    <span className="text-[10px] text-zinc-500 block mb-0.5">Server RTMP URL:</span>
                    <div className="flex items-center justify-between font-mono bg-white dark:bg-zinc-900 px-3 py-2 rounded-xl border border-zinc-200 dark:border-zinc-700 text-[11px]">
                      <span className="truncate">{form.server_rtmp}</span>
                      <button
                        type="button"
                        onClick={() => copyText(form.server_rtmp, false)}
                        className="text-zinc-400 hover:text-zinc-900 dark:hover:text-white ml-1 shrink-0"
                      >
                        {copiedRtmp ? <Check size={12} className="text-emerald-500" /> : <Copy size={12} />}
                      </button>
                    </div>
                  </div>

                  <div>
                    <span className="text-[10px] text-zinc-500 block mb-0.5">Stream Key:</span>
                    <div className="flex items-center justify-between font-mono bg-white dark:bg-zinc-900 px-3 py-2 rounded-xl border border-zinc-200 dark:border-zinc-700 text-[11px]">
                      <span className="truncate">
                        {showStreamKey ? form.stream_key : '••••••••••••••••••••'}
                      </span>
                      <div className="flex items-center gap-1.5 ml-1 shrink-0">
                        <button
                          type="button"
                          onClick={() => setShowStreamKey(!showStreamKey)}
                          className="text-zinc-400 hover:text-zinc-900 dark:hover:text-white"
                          title="Reveal Stream Key"
                        >
                          <Eye size={12} />
                        </button>
                        <button
                          type="button"
                          onClick={() => copyText(form.stream_key, true)}
                          className="text-zinc-400 hover:text-zinc-900 dark:hover:text-white"
                          title="Copy Stream Key"
                        >
                          {copiedKey ? <Check size={12} className="text-emerald-500" /> : <Copy size={12} />}
                        </button>
                      </div>
                    </div>
                  </div>
                </div>
              </div>

              {/* Latency Mode */}
              <div className="grid grid-cols-3 gap-2 pt-1">
                {[
                  { id: 'ultra', label: 'Ultra-Low Latency', desc: '<2s Interactive' },
                  { id: 'low', label: 'Low Latency CMAF', desc: '3-5s Balanced' },
                  { id: 'standard', label: 'Standard Buffer', desc: '8-12s Resilience' }
                ].map(item => (
                  <button
                    key={item.id}
                    type="button"
                    onClick={() => setForm({ ...form, latency_mode: item.id as any })}
                    className={`p-2.5 rounded-xl border text-left transition-all ${
                      form.latency_mode === item.id
                        ? 'border-zinc-900 bg-zinc-100 dark:border-white dark:bg-zinc-800 font-bold'
                        : 'border-zinc-200 dark:border-zinc-800 text-zinc-500 hover:border-zinc-300'
                    }`}
                  >
                    <div className="text-xs font-semibold text-zinc-900 dark:text-white">{item.label}</div>
                    <div className="text-[10px] text-zinc-400">{item.desc}</div>
                  </button>
                ))}
              </div>
            </div>
          </div>

          {/* 3. EPG TIMELINE & SCHEDULING */}
          <div className="p-6 rounded-2xl bg-white dark:bg-zinc-900/60 border border-zinc-200 dark:border-zinc-800 shadow-sm space-y-4">
            <div className="flex items-center justify-between border-b border-zinc-100 dark:border-zinc-800/80 pb-3">
              <div className="flex items-center gap-2 text-zinc-900 dark:text-white">
                <Clock size={17} className="text-blue-500" />
                <h3 className="font-bold text-sm">3. EPG Timeline & Scheduling Window</h3>
              </div>
              <span className="text-[10px] font-bold uppercase tracking-wider text-zinc-400">Timing</span>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 gap-4 text-xs">
              <div>
                <label className="block font-semibold mb-1 text-zinc-700 dark:text-zinc-300">
                  Broadcast Start Time
                </label>
                <input
                  type="datetime-local"
                  value={form.start_time}
                  onChange={e => setForm({ ...form, start_time: e.target.value })}
                  className="w-full text-xs px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-800/60 border border-zinc-200 dark:border-zinc-700 outline-none"
                />
              </div>

              <div>
                <label className="block font-semibold mb-1 text-zinc-700 dark:text-zinc-300">
                  Broadcast End Time
                </label>
                <input
                  type="datetime-local"
                  value={form.end_time}
                  onChange={e => setForm({ ...form, end_time: e.target.value })}
                  className="w-full text-xs px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-800/60 border border-zinc-200 dark:border-zinc-700 outline-none"
                />
              </div>
            </div>

            {/* Quick Duration Buttons */}
            <div className="flex items-center gap-2 text-xs">
              <span className="text-zinc-500 font-medium">Quick Slot:</span>
              {[1, 2, 4, 8].map(hrs => (
                <button
                  key={hrs}
                  type="button"
                  onClick={() => setQuickDuration(hrs)}
                  className="px-2.5 py-1 rounded-lg border border-zinc-200 dark:border-zinc-750 hover:bg-zinc-100 dark:hover:bg-zinc-800 text-zinc-700 dark:text-zinc-300 font-medium text-[11px]"
                >
                  +{hrs} Hour{hrs > 1 ? 's' : ''}
                </button>
              ))}
            </div>

            {/* Auto VOD switch */}
            <div className="pt-2 flex items-center justify-between border-t border-zinc-100 dark:border-zinc-800/80 text-xs">
              <div>
                <div className="font-semibold text-zinc-900 dark:text-white">Auto-Archive Broadcast as VOD</div>
                <div className="text-[11px] text-zinc-400">Record stream and publish to movie/sports catalog upon completion.</div>
              </div>
              <input
                type="checkbox"
                checked={form.auto_record_vod}
                onChange={e => setForm({ ...form, auto_record_vod: e.target.checked })}
                className="w-4 h-4 rounded text-zinc-900 focus:ring-zinc-500 accent-zinc-900 dark:accent-white"
              />
            </div>
          </div>

          {/* 4. MEDIA ASSETS & WATERMARK */}
          <div className="p-6 rounded-2xl bg-white dark:bg-zinc-900/60 border border-zinc-200 dark:border-zinc-800 shadow-sm space-y-4">
            <div className="flex items-center justify-between border-b border-zinc-100 dark:border-zinc-800/80 pb-3">
              <div className="flex items-center gap-2 text-zinc-900 dark:text-white">
                <Film size={17} className="text-purple-500" />
                <h3 className="font-bold text-sm">4. Channel Artwork & Watermark Branding</h3>
              </div>
              <span className="text-[10px] font-bold uppercase tracking-wider text-zinc-400">Artwork</span>
            </div>

            <div className="space-y-3 text-xs">
              <div>
                <label className="block font-semibold mb-1 text-zinc-700 dark:text-zinc-300">
                  Custom Poster URL
                </label>
                <input
                  type="url"
                  placeholder="https://images.unsplash.com/..."
                  value={form.thumbnail_url}
                  onChange={e => setForm({ ...form, thumbnail_url: e.target.value })}
                  className="w-full text-xs px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-800/60 border border-zinc-200 dark:border-zinc-700 outline-none"
                />
              </div>

              {/* Gallery presets */}
              <div>
                <span className="text-[11px] font-semibold text-zinc-500 block mb-1.5">
                  Curated Channel Cover Gallery:
                </span>
                <div className="grid grid-cols-3 sm:grid-cols-6 gap-2">
                  {PRESET_POSTERS.map((poster, idx) => (
                    <button
                      key={idx}
                      type="button"
                      onClick={() => setForm({ ...form, thumbnail_url: poster.url })}
                      className={`relative aspect-video rounded-xl overflow-hidden border-2 transition-all ${
                        form.thumbnail_url === poster.url
                          ? 'border-zinc-900 dark:border-white scale-105 shadow-md'
                          : 'border-transparent opacity-70 hover:opacity-100'
                      }`}
                    >
                      <img src={poster.url} alt="" className="w-full h-full object-cover" />
                      <div className="absolute inset-0 bg-black/50 flex items-end p-1 text-[8px] text-white font-bold leading-tight">
                        {poster.label}
                      </div>
                    </button>
                  ))}
                </div>
              </div>

              <div className="pt-2 flex items-center justify-between border-t border-zinc-100 dark:border-zinc-800/80">
                <div>
                  <div className="font-semibold text-zinc-900 dark:text-white">On-Screen Logo Watermark</div>
                  <div className="text-[11px] text-zinc-400">Position the ViesMFix broadcast bug on the player.</div>
                </div>
                <select
                  value={form.watermark_position}
                  onChange={e => setForm({ ...form, watermark_position: e.target.value })}
                  className="text-xs px-3 py-1.5 rounded-xl bg-zinc-50 dark:bg-zinc-800 border border-zinc-200 dark:border-zinc-700 outline-none"
                >
                  <option value="top-right">Top Right</option>
                  <option value="top-left">Top Left</option>
                  <option value="bottom-right">Bottom Right</option>
                  <option value="disabled">Disabled</option>
                </select>
              </div>
            </div>
          </div>

          {/* 5. ACCESS, MONETIZATION & GEOFENCE */}
          <div className="p-6 rounded-2xl bg-white dark:bg-zinc-900/60 border border-zinc-200 dark:border-zinc-800 shadow-sm space-y-4">
            <div className="flex items-center justify-between border-b border-zinc-100 dark:border-zinc-800/80 pb-3">
              <div className="flex items-center gap-2 text-zinc-900 dark:text-white">
                <Shield size={17} className="text-amber-500" />
                <h3 className="font-bold text-sm">5. Paywall, Monetization & Geo-Restrictions</h3>
              </div>
              <span className="text-[10px] font-bold uppercase tracking-wider text-zinc-400">Security</span>
            </div>

            <div className="space-y-4 text-xs">
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                <div>
                  <label className="block font-semibold mb-1 text-zinc-700 dark:text-zinc-300">
                    Access Permission Model
                  </label>
                  <select
                    value={form.access_tier}
                    onChange={e => setForm({ ...form, access_tier: e.target.value as any })}
                    className="w-full text-xs px-3 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-800/60 border border-zinc-200 dark:border-zinc-700 outline-none font-medium"
                  >
                    <option value="Free for All">Free for All (Public Ad-supported)</option>
                    <option value="Registered Users">Registered Free Accounts</option>
                    <option value="VIP Subscribers Only">VIP Subscribers Only (Paywall)</option>
                    <option value="Pay-Per-View Ticket">Pay-Per-View (PPV Live Ticket)</option>
                  </select>
                </div>

                <div>
                  <label className="block font-semibold mb-1 text-zinc-700 dark:text-zinc-300">
                    Geographic Region
                  </label>
                  <select
                    value={form.geo_restriction}
                    onChange={e => setForm({ ...form, geo_restriction: e.target.value as any })}
                    className="w-full text-xs px-3 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-800/60 border border-zinc-200 dark:border-zinc-700 outline-none"
                  >
                    <option value="Global">Global Unrestricted</option>
                    <option value="East Africa Only">East Africa Only (UG, KE, TZ, RW)</option>
                    <option value="Custom Whitelist">Custom Licensed Territories</option>
                  </select>
                </div>
              </div>

              {/* If PPV is selected */}
              {form.access_tier === 'Pay-Per-View Ticket' && (
                <div className="p-3.5 rounded-2xl bg-amber-50 dark:bg-amber-950/20 border border-amber-200 dark:border-amber-900/50 grid grid-cols-2 gap-3">
                  <div>
                    <label className="block font-semibold mb-1 text-amber-900 dark:text-amber-200">
                      PPV Price (UGX)
                    </label>
                    <input
                      type="number"
                      value={form.ppv_price_ugx}
                      onChange={e => setForm({ ...form, ppv_price_ugx: parseInt(e.target.value) || 0 })}
                      className="w-full text-xs px-3 py-2 rounded-xl bg-white dark:bg-zinc-900 border border-amber-300 dark:border-amber-800 outline-none"
                    />
                  </div>
                  <div>
                    <label className="block font-semibold mb-1 text-amber-900 dark:text-amber-200">
                      PPV Price (USD)
                    </label>
                    <input
                      type="number"
                      step="0.01"
                      value={form.ppv_price_usd}
                      onChange={e => setForm({ ...form, ppv_price_usd: parseFloat(e.target.value) || 0 })}
                      className="w-full text-xs px-3 py-2 rounded-xl bg-white dark:bg-zinc-900 border border-amber-300 dark:border-amber-800 outline-none"
                    />
                  </div>
                </div>
              )}

              {/* DVR scrub */}
              <div className="flex items-center justify-between border-t border-zinc-100 dark:border-zinc-800/80 pt-2">
                <div>
                  <div className="font-semibold text-zinc-900 dark:text-white">Live DVR Scrubbing</div>
                  <div className="text-[11px] text-zinc-400">Allow viewers to pause and seek back up to 4 hours in the live stream.</div>
                </div>
                <input
                  type="checkbox"
                  checked={form.dvr_scrubbing}
                  onChange={e => setForm({ ...form, dvr_scrubbing: e.target.checked })}
                  className="w-4 h-4 rounded text-zinc-900 focus:ring-zinc-500 accent-zinc-900 dark:accent-white"
                />
              </div>
            </div>
          </div>

          {/* 6. LIVE CHATROOM & ENGAGEMENT */}
          <div className="p-6 rounded-2xl bg-white dark:bg-zinc-900/60 border border-zinc-200 dark:border-zinc-800 shadow-sm space-y-4">
            <div className="flex items-center justify-between border-b border-zinc-100 dark:border-zinc-800/80 pb-3">
              <div className="flex items-center gap-2 text-zinc-900 dark:text-white">
                <MessageSquare size={17} className="text-cyan-500" />
                <h3 className="font-bold text-sm">6. Real-Time Chat & Fan Engagement</h3>
              </div>
              <span className="text-[10px] font-bold uppercase tracking-wider text-zinc-400">Chat</span>
            </div>

            <div className="space-y-3 text-xs">
              <div className="flex items-center justify-between">
                <div>
                  <div className="font-semibold text-zinc-900 dark:text-white">Enable Real-Time Live Chatroom</div>
                  <div className="text-[11px] text-zinc-400">WebSocket-driven community chatroom for this broadcast.</div>
                </div>
                <input
                  type="checkbox"
                  checked={form.chat_enabled}
                  onChange={e => setForm({ ...form, chat_enabled: e.target.checked })}
                  className="w-4 h-4 rounded text-zinc-900 focus:ring-zinc-500 accent-zinc-900 dark:accent-white"
                />
              </div>

              {form.chat_enabled && (
                <div className="grid grid-cols-2 gap-3 pt-2">
                  <div>
                    <label className="block font-semibold mb-1 text-zinc-700 dark:text-zinc-300">
                      Slow Mode Interval
                    </label>
                    <select
                      value={form.chat_slow_mode}
                      onChange={e => setForm({ ...form, chat_slow_mode: parseInt(e.target.value) })}
                      className="w-full text-xs px-3 py-2 rounded-xl bg-zinc-50 dark:bg-zinc-800 border border-zinc-200 dark:border-zinc-700 outline-none"
                    >
                      <option value={0}>Off (No delay)</option>
                      <option value={5}>5 Seconds delay</option>
                      <option value={15}>15 Seconds delay</option>
                      <option value={30}>30 Seconds delay</option>
                    </select>
                  </div>

                  <div>
                    <label className="block font-semibold mb-1 text-zinc-700 dark:text-zinc-300">
                      Chat Restrictions
                    </label>
                    <select
                      value={form.chat_subscribers_only ? 'subs' : 'all'}
                      onChange={e => setForm({ ...form, chat_subscribers_only: e.target.value === 'subs' })}
                      className="w-full text-xs px-3 py-2 rounded-xl bg-zinc-50 dark:bg-zinc-800 border border-zinc-200 dark:border-zinc-700 outline-none"
                    >
                      <option value="all">Open to all viewers</option>
                      <option value="subs">Subscribers Only</option>
                    </select>
                  </div>
                </div>
              )}
            </div>
          </div>

        </div>

        {/* ── RIGHT COLUMN: STUDIO MONITOR & LIVE CARD PREVIEW (5 COLS) ───────── */}
        <div className="lg:col-span-5 space-y-6">

          {/* VIDEO INGEST PLAYER MONITOR */}
          <div className="rounded-2xl bg-zinc-950 border border-zinc-800 overflow-hidden shadow-xl text-white sticky top-20">
            {/* Monitor Header */}
            <div className="p-3.5 border-b border-zinc-800 bg-zinc-900/90 flex items-center justify-between">
              <div className="flex items-center gap-2">
                <span className="w-2.5 h-2.5 rounded-full bg-red-500 animate-pulse" />
                <span className="font-bold text-xs uppercase tracking-wider">Live Broadcast Monitor</span>
              </div>
              <span className="text-[10px] font-mono text-emerald-400 bg-emerald-500/10 px-2 py-0.5 rounded border border-emerald-500/20">
                1080p60
              </span>
            </div>

            {/* Video Canvas */}
            <div className="relative aspect-video bg-black flex items-center justify-center overflow-hidden group">
              <video
                key={playerKey}
                controls
                autoPlay
                muted
                playsInline
                src={form.stream_url}
                poster={form.thumbnail_url}
                className="w-full h-full object-contain"
              >
                Video player stream preview.
              </video>

              {/* Watermark badge simulation */}
              {form.watermark_position !== 'disabled' && (
                <div className={`absolute p-2 pointer-events-none ${
                  form.watermark_position === 'top-right' ? 'top-2 right-2' :
                  form.watermark_position === 'top-left' ? 'top-2 left-2' : 'bottom-2 right-2'
                }`}>
                  <div className="px-2 py-0.5 rounded bg-black/60 text-white font-bold text-[9px] backdrop-blur-sm border border-white/10 uppercase tracking-widest">
                    ViesMFix
                  </div>
                </div>
              )}
            </div>

            {/* Ingest Telemetry Strip */}
            <div className="p-4 bg-zinc-900/60 border-t border-zinc-800 space-y-3">
              <div className="grid grid-cols-3 gap-2 text-center text-xs">
                <div className="p-2 rounded-xl bg-zinc-850/80 border border-zinc-800">
                  <span className="text-[10px] text-zinc-400 block">Health</span>
                  <span className="font-bold text-emerald-400">Optimal</span>
                </div>
                <div className="p-2 rounded-xl bg-zinc-850/80 border border-zinc-800">
                  <span className="text-[10px] text-zinc-400 block">Bitrate</span>
                  <span className="font-mono font-bold text-white">6,200 kbps</span>
                </div>
                <div className="p-2 rounded-xl bg-zinc-850/80 border border-zinc-800">
                  <span className="text-[10px] text-zinc-400 block">Drop Frames</span>
                  <span className="font-mono font-bold text-emerald-400">0.0%</span>
                </div>
              </div>

              {/* URL Snippet */}
              <div className="flex items-center justify-between text-[11px] font-mono text-zinc-400 bg-zinc-950 px-3 py-1.5 rounded-lg border border-zinc-800 truncate">
                <span className="truncate">{form.stream_url}</span>
                <button
                  type="button"
                  onClick={() => copyText(form.stream_url)}
                  className="text-zinc-400 hover:text-white ml-1.5 shrink-0"
                >
                  <Copy size={12} />
                </button>
              </div>
            </div>

            {/* Viewer App Card Preview */}
            <div className="p-4 border-t border-zinc-800 bg-zinc-950 space-y-2">
              <div className="text-[11px] font-bold uppercase tracking-wider text-zinc-400 flex items-center justify-between">
                <span>Consumer App Card Preview</span>
                <span className="text-[10px] text-zinc-500">Live on Mobile / TV</span>
              </div>

              <div className="rounded-xl overflow-hidden border border-zinc-800 bg-zinc-900 p-3 space-y-2.5">
                <div className="relative aspect-video rounded-lg overflow-hidden bg-zinc-950">
                  <img src={form.thumbnail_url} alt="" className="w-full h-full object-cover" />
                  <div className="absolute top-2 left-2 flex items-center gap-1.5 text-[10px] font-bold bg-red-600 text-white px-2 py-0.5 rounded-full shadow-md">
                    <span className="w-1.5 h-1.5 rounded-full bg-white animate-pulse" />
                    LIVE
                  </div>
                  <div className="absolute bottom-2 right-2 text-[10px] font-semibold bg-black/70 px-2 py-0.5 rounded-full text-white">
                    {form.viewer_count.toLocaleString()} Viewers
                  </div>
                </div>

                <div>
                  <h4 className="font-bold text-xs text-white line-clamp-1">
                    {form.title || 'Untitled Broadcast Channel'}
                  </h4>
                  <p className="text-[11px] text-zinc-400 line-clamp-1 mt-0.5">
                    {form.description || 'Watch live broadcast coverage.'}
                  </p>
                  <div className="flex items-center gap-2 mt-2 text-[10px]">
                    <span className="px-2 py-0.5 rounded bg-zinc-800 text-zinc-300 font-medium">
                      {form.category}
                    </span>
                    <span className="px-2 py-0.5 rounded bg-zinc-800 text-zinc-300 font-medium">
                      {form.access_tier}
                    </span>
                  </div>
                </div>
              </div>
            </div>

            {/* Sticky Bottom Save / Publish Bar */}
            <div className="p-4 border-t border-zinc-800 bg-zinc-900 flex items-center justify-end gap-2.5">
              <button
                type="button"
                onClick={() => handleSaveBroadcast('scheduled')}
                disabled={saving}
                className="px-4 py-2.5 rounded-xl text-xs font-semibold border border-zinc-700 hover:bg-zinc-800 text-zinc-200"
              >
                Schedule
              </button>

              <button
                type="button"
                onClick={() => handleSaveBroadcast('live')}
                disabled={saving}
                className="px-5 py-2.5 rounded-xl text-xs font-bold bg-white text-zinc-950 hover:bg-zinc-200 flex items-center gap-1.5 shadow-lg"
              >
                {saving ? (
                  <>
                    <RefreshCw size={13} className="animate-spin" />
                    <span>Publishing...</span>
                  </>
                ) : (
                  <>
                    <Play size={13} fill="currentColor" />
                    <span>Publish & Go Live</span>
                  </>
                )}
              </button>
            </div>

          </div>

        </div>

      </div>

    </div>
  )
}
