import React, { useEffect, useState } from 'react'
import { api } from '@/lib/api'
import BulkEpisodeUploader from '@/components/series/BulkEpisodeUploader'
import TmdbSeriesBrowserModal from '@/components/series/TmdbSeriesBrowserModal'
import {
  Tv, Plus, Search, UploadCloud, Sparkles, Edit3, Trash2, Archive,
  CheckCircle2, Eye, EyeOff, ArrowUp, ArrowDown, BarChart3, Film,
  AlertTriangle, Loader2, X, RefreshCw
} from 'lucide-react'

const GENRE_OPTIONS = [
  'Action', 'Adventure', 'Animation', 'Comedy', 'Crime', 'Documentary',
  'Drama', 'Family', 'Fantasy', 'Horror', 'Mystery', 'Sci-Fi', 'Thriller'
]

const LANGUAGE_OPTIONS = ['English', 'Spanish', 'French', 'Japanese', 'Korean', 'Arabic', 'Hindi', 'Swahili']
const RATING_OPTIONS = ['TV-Y', 'TV-G', 'TV-PG', 'TV-14', 'TV-MA', 'PG', 'PG-13', 'R']

export default function SeriesManagement() {
  const [seriesList, setSeriesList] = useState<any[]>([])
  const [selectedId, setSelectedId] = useState<number | null>(null)
  const [detail, setDetail] = useState<any | null>(null)
  const [selectedSeasonId, setSelectedSeasonId] = useState<number | null>(null)
  const [activeTab, setActiveTab] = useState<'episodes' | 'details' | 'analytics'>('episodes')
  const [search, setSearch] = useState('')
  const [includeArchived, setIncludeArchived] = useState(false)
  const [loading, setLoading] = useState(true)
  const [statusMsg, setStatusMsg] = useState<string | null>(null)
  const [errorMsg, setErrorMsg] = useState<string | null>(null)

  // Modals
  const [showCreateSeries, setShowCreateSeries] = useState(false)
  const [showBulkUploader, setShowBulkUploader] = useState(false)
  const [showTmdbModal, setShowTmdbModal] = useState(false)
  const [showAddSeason, setShowAddSeason] = useState(false)
  const [editingEpisode, setEditingEpisode] = useState<any | null>(null)
  const [confirmDelete, setConfirmDelete] = useState<{ type: 'series' | 'season' | 'episode'; id: number; label: string } | null>(null)

  // Series form state (create or edit)
  const [formSeries, setFormSeries] = useState<any>({
    title: '', tagline: '', description: '', poster_url: '', background_url: '',
    genres: ['Drama'], languages: ['English'], release_year: new Date().getFullYear(),
    content_rating: 'TV-14', content_kind: 'series', content_type: 'tv_series',
    status: 'Returning Series', streaming_quality: '1080p', is_premium: false,
    rights_verified: true, cast_crew: [],
  })
  const [castInput, setCastInput] = useState('')

  // Season create state
  const [newSeason, setNewSeason] = useState({ season_number: 1, title: 'Season 1', description: '' })

  // TMDB modal state
  const [tmdbQuery, setTmdbQuery] = useState('')
  const [tmdbResults, setTmdbResults] = useState<any[]>([])
  const [tmdbPreview, setTmdbPreview] = useState<any | null>(null)
  const [tmdbSeasonNumber, setTmdbSeasonNumber] = useState<number>(1)
  const [tmdbSeasonEpisodes, setTmdbSeasonEpisodes] = useState<any[]>([])
  const [tmdbLoading, setTmdbLoading] = useState(false)

  // Analytics state
  const [analytics, setAnalytics] = useState<any | null>(null)

  const loadSeriesList = async (keepSelected = true) => {
    setLoading(true)
    try {
      const res = await api.get('/admin/series/', { params: { search: search || undefined, include_archived: includeArchived } })
      const items = res.data?.series || []
      setSeriesList(items)
      if (!keepSelected && items.length > 0) {
        setSelectedId(items[0].id)
      } else if (selectedId === null && items.length > 0) {
        setSelectedId(items[0].id)
      }
    } catch {
      setErrorMsg('Failed to load series list')
    } finally {
      setLoading(false)
    }
  }

  const loadSeriesDetail = async (id: number) => {
    try {
      const res = await api.get(`/admin/series/${id}`)
      const sr = res.data?.series
      setDetail(sr)
      setFormSeries({
        title: sr.title || '',
        tagline: sr.tagline || '',
        description: sr.description || '',
        poster_url: sr.poster_url || '',
        background_url: sr.background_url || '',
        genres: sr.genres || [],
        languages: sr.languages || ['English'],
        release_year: sr.release_year || new Date().getFullYear(),
        content_rating: sr.content_rating || 'TV-14',
        content_kind: sr.content_kind || 'series',
        content_type: sr.content_type || 'tv_series',
        status: sr.status || sr.tmdb_status || 'Returning Series',
        streaming_quality: sr.streaming_quality || '1080p',
        is_premium: Boolean(sr.is_premium),
        rights_verified: sr.rights_verified ?? true,
        cast_crew: sr.cast_crew || [],
      })
      const seasons = sr.seasons || []
      if (seasons.length > 0) {
        setSelectedSeasonId(prev => (seasons.some((s: any) => s.id === prev) ? prev : seasons[0].id))
      } else {
        setSelectedSeasonId(null)
      }
    } catch {
      setErrorMsg('Failed to load series details')
    }
  }

  const loadAnalytics = async (id: number) => {
    try {
      const res = await api.get(`/admin/series/${id}/analytics`)
      setAnalytics(res.data?.analytics || null)
    } catch {
      setAnalytics(null)
    }
  }

  useEffect(() => {
    loadSeriesList()
  }, [includeArchived])

  useEffect(() => {
    if (selectedId) {
      loadSeriesDetail(selectedId)
      if (activeTab === 'analytics') loadAnalytics(selectedId)
    } else {
      setDetail(null)
    }
  }, [selectedId])

  useEffect(() => {
    if (selectedId && activeTab === 'analytics') {
      loadAnalytics(selectedId)
    }
  }, [activeTab])

  const handleCreateSeries = async (e: React.FormEvent) => {
    e.preventDefault()
    setErrorMsg(null)
    try {
      const res = await api.post('/admin/series/', formSeries)
      const created = res.data?.series
      setShowCreateSeries(false)
      setStatusMsg(`Created "${created.title}"`)
      await loadSeriesList()
      setSelectedId(created.id)
    } catch (err: any) {
      setErrorMsg(err?.response?.data?.detail || 'Failed to create series')
    }
  }

  const handleSaveSeriesDetails = async (e: React.FormEvent) => {
    e.preventDefault()
    if (!detail) return
    setErrorMsg(null)
    try {
      await api.patch(`/admin/series/${detail.id}`, formSeries)
      setStatusMsg('Series details saved')
      await loadSeriesDetail(detail.id)
      await loadSeriesList()
    } catch {
      setErrorMsg('Failed to update series')
    }
  }

  const handleToggleSeriesPublish = async () => {
    if (!detail) return
    try {
      await api.patch(`/admin/series/${detail.id}`, { is_published: !detail.is_published })
      setStatusMsg(detail.is_published ? 'Series unpublished' : 'Series published')
      await loadSeriesDetail(detail.id)
      await loadSeriesList()
    } catch {
      setErrorMsg('Failed to update publication status')
    }
  }

  const handleArchiveSeries = async () => {
    if (!detail) return
    try {
      await api.post(`/admin/series/${detail.id}/archive`, null, { params: { archive: !detail.is_archived } })
      setStatusMsg(detail.is_archived ? 'Series restored' : 'Series archived')
      await loadSeriesDetail(detail.id)
      await loadSeriesList()
    } catch {
      setErrorMsg('Failed to archive series')
    }
  }

  const handleCreateSeason = async (e: React.FormEvent) => {
    e.preventDefault()
    if (!detail) return
    setErrorMsg(null)
    try {
      const res = await api.post(`/admin/series/${detail.id}/seasons`, newSeason)
      setShowAddSeason(false)
      setStatusMsg(`Created ${res.data.season.title}`)
      await loadSeriesDetail(detail.id)
      setSelectedSeasonId(res.data.season.id)
    } catch (err: any) {
      setErrorMsg(err?.response?.data?.detail || 'Failed to create season')
    }
  }

  const handlePublishSeason = async (seasonId: number, publish: boolean) => {
    try {
      const res = await api.post(`/admin/series/seasons/${seasonId}/publish`, { publish })
      const skipped = res.data?.skipped_episodes || []
      if (skipped.length > 0) {
        setStatusMsg(`Updated season. ${skipped.length} episode(s) skipped (not ready or rights unverified).`)
      } else {
        setStatusMsg(publish ? 'Season published' : 'Season unpublished')
      }
      if (detail) await loadSeriesDetail(detail.id)
    } catch {
      setErrorMsg('Failed to update season status')
    }
  }

  const handlePublishEpisode = async (ep: any) => {
    setErrorMsg(null)
    try {
      await api.post(`/admin/series/episodes/${ep.id}/publish`, { publish: !ep.is_published })
      setStatusMsg(ep.is_published ? `Unpublished Ep ${ep.episode_number}` : `Published Ep ${ep.episode_number}`)
      if (detail) await loadSeriesDetail(detail.id)
    } catch (err: any) {
      const payload = err?.response?.data?.error || err?.response?.data?.detail
      const blockers = payload?.blockers
      setErrorMsg(blockers ? `Cannot publish: ${blockers.join(', ')}. Upload or attach a video first.` : 'Failed to publish episode')
    }
  }

  const handleSaveEpisodeEdit = async (e: React.FormEvent) => {
    e.preventDefault()
    if (!editingEpisode) return
    try {
      const hasVideoUrl = Boolean((editingEpisode.video_url || '').trim())
      const nextUploadStatus = hasVideoUrl && (!editingEpisode.upload_status || editingEpisode.upload_status === 'draft')
        ? 'ready'
        : editingEpisode.upload_status
      await api.patch(`/admin/series/episodes/${editingEpisode.id}`, {
        episode_number: Number(editingEpisode.episode_number),
        title: editingEpisode.title,
        description: editingEpisode.description,
        thumbnail_url: editingEpisode.thumbnail_url,
        video_url: editingEpisode.video_url,
        upload_status: nextUploadStatus,
        air_date: editingEpisode.air_date || null,
        duration: editingEpisode.duration ? Number(editingEpisode.duration) : null,
        availability_override: editingEpisode.availability_override || 'auto',
        intro_start_sec: editingEpisode.intro_start_sec !== '' && editingEpisode.intro_start_sec != null ? Number(editingEpisode.intro_start_sec) : null,
        intro_end_sec: editingEpisode.intro_end_sec !== '' && editingEpisode.intro_end_sec != null ? Number(editingEpisode.intro_end_sec) : null,
        recap_start_sec: editingEpisode.recap_start_sec !== '' && editingEpisode.recap_start_sec != null ? Number(editingEpisode.recap_start_sec) : null,
        recap_end_sec: editingEpisode.recap_end_sec !== '' && editingEpisode.recap_end_sec != null ? Number(editingEpisode.recap_end_sec) : null,
        credits_start_sec: editingEpisode.credits_start_sec !== '' && editingEpisode.credits_start_sec != null ? Number(editingEpisode.credits_start_sec) : null,
        is_premium: Boolean(editingEpisode.is_premium),
        rights_verified: Boolean(editingEpisode.rights_verified),
      })
      if (Array.isArray(editingEpisode.subtitles)) {
        await api.put(`/admin/series/episodes/${editingEpisode.id}/subtitles`, {
          subtitles: editingEpisode.subtitles,
        }).catch(() => {})
      }
      setEditingEpisode(null)
      setStatusMsg('Episode metadata, playback markers & subtitles updated')
      if (detail) await loadSeriesDetail(detail.id)
    } catch (err: any) {
      setErrorMsg(err?.response?.data?.detail || 'Failed to update episode')
    }
  }

  const handleMoveEpisode = async (season: any, index: number, dir: -1 | 1) => {
    const eps = [...(season.episodes || [])]
    const target = index + dir
    if (target < 0 || target >= eps.length) return
    const [moved] = eps.splice(index, 1)
    eps.splice(target, 0, moved)
    try {
      await api.post(`/admin/series/seasons/${season.id}/episodes/reorder`, {
        episode_ids: eps.map((e: any) => e.id),
        renumber: false,
      })
      if (detail) await loadSeriesDetail(detail.id)
    } catch {
      setErrorMsg('Failed to reorder episodes')
    }
  }

  const handleConfirmDelete = async () => {
    if (!confirmDelete) return
    try {
      if (confirmDelete.type === 'series') {
        await api.delete(`/admin/series/${confirmDelete.id}`, { params: { confirm: true } })
        setSelectedId(null)
      } else if (confirmDelete.type === 'season') {
        await api.delete(`/admin/series/seasons/${confirmDelete.id}`, { params: { confirm: true } })
      } else {
        await api.delete(`/admin/series/episodes/${confirmDelete.id}`, { params: { confirm: true } })
      }
      setStatusMsg(`Deleted ${confirmDelete.label}`)
      setConfirmDelete(null)
      await loadSeriesList(false)
      if (detail && confirmDelete.type !== 'series') await loadSeriesDetail(detail.id)
    } catch {
      setErrorMsg('Failed to delete item')
    }
  }

  // TMDB Search & Import
  const handleTmdbSearch = async () => {
    if (!tmdbQuery.trim()) return
    setTmdbLoading(true)
    try {
      const res = await api.get('/admin/series/tmdb/search', { params: { q: tmdbQuery } })
      setTmdbResults(res.data?.results || [])
    } catch {
      setErrorMsg('TMDB search failed (check TMDB_API_KEY)')
    } finally {
      setTmdbLoading(false)
    }
  }

  const handleSelectTmdbSeries = async (tmdbId: number) => {
    setTmdbLoading(true)
    try {
      const res = await api.get(`/admin/series/tmdb/tv/${tmdbId}`)
      setTmdbPreview(res.data)
      const firstSeason = res.data?.seasons?.find((s: any) => s.season_number >= 1)?.season_number ?? 1
      setTmdbSeasonNumber(firstSeason)
      const snRes = await api.get(`/admin/series/tmdb/tv/${tmdbId}/season/${firstSeason}`)
      setTmdbSeasonEpisodes(snRes.data?.episodes || [])
    } catch {
      setErrorMsg('Failed to load TMDB TV details')
    } finally {
      setTmdbLoading(false)
    }
  }

  const handleApplyTmdbImport = async () => {
    if (!tmdbPreview) return
    try {
      let targetSeriesId = detail?.id
      if (!targetSeriesId) {
        const created = await api.post('/admin/series/', {
          title: tmdbPreview.title,
          description: tmdbPreview.description,
          poster_url: tmdbPreview.poster_url,
          background_url: tmdbPreview.background_url,
          genres: tmdbPreview.genres,
          languages: tmdbPreview.languages,
          release_year: tmdbPreview.release_year,
          cast_crew: tmdbPreview.cast_crew,
          content_rating: tmdbPreview.content_rating,
          tmdb_id: tmdbPreview.tmdb_id,
        })
        targetSeriesId = created.data.series.id
      }
      const snMeta = tmdbPreview.seasons?.find((s: any) => s.season_number === tmdbSeasonNumber)
      await api.post(`/admin/series/${targetSeriesId}/import-tmdb`, {
        tmdb_id: tmdbPreview.tmdb_id,
        title: tmdbPreview.title,
        description: tmdbPreview.description,
        poster_url: tmdbPreview.poster_url,
        background_url: tmdbPreview.background_url,
        genres: tmdbPreview.genres,
        languages: tmdbPreview.languages,
        release_year: tmdbPreview.release_year,
        cast_crew: tmdbPreview.cast_crew,
        content_rating: tmdbPreview.content_rating,
        season_number: tmdbSeasonNumber,
        season_title: snMeta?.title || `Season ${tmdbSeasonNumber}`,
        season_description: snMeta?.description || '',
        season_poster_url: snMeta?.poster_url || '',
        episodes: tmdbSeasonEpisodes,
      })
      setShowTmdbModal(false)
      setStatusMsg('Imported TMDB metadata (upload episode videos separately via Bulk Upload)')
      await loadSeriesList()
      setSelectedId(targetSeriesId)
      await loadSeriesDetail(targetSeriesId)
    } catch {
      setErrorMsg('Failed to apply TMDB import')
    }
  }

  const activeSeason = detail?.seasons?.find((s: any) => s.id === selectedSeasonId) || null

  return (
    <div className="space-y-6">
      {/* Top Action Bar */}
      <div className="flex flex-wrap items-center justify-between gap-4">
        <div>
          <h1 className="text-2xl font-bold text-zinc-900 dark:text-white flex items-center gap-2">
            <Tv size={24} className="text-blue-500" /> Series & Bulk Episode Management
          </h1>
          <p className="text-sm text-zinc-500 dark:text-zinc-400">
            Manage television series, multipart movies, seasons, bulk Cloudflare video uploads, TMDB metadata, and episode analytics.
          </p>
        </div>
        <div className="flex items-center gap-2">
          <button
            onClick={() => { setShowTmdbModal(true); setTmdbPreview(null) }}
            className="px-4 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 text-sm font-medium text-zinc-700 dark:text-zinc-200 hover:bg-zinc-50 dark:hover:bg-surface-800 flex items-center gap-2"
          >
            <Sparkles size={15} className="text-amber-500" /> Import TMDB Series
          </button>
          <button
            onClick={() => {
              setFormSeries({
                title: '', description: '', poster_url: '', background_url: '',
                genres: ['Drama'], languages: ['English'], release_year: new Date().getFullYear(),
                content_rating: 'TV-14', content_kind: 'series', rights_verified: true, cast_crew: [],
              })
              setShowCreateSeries(true)
            }}
            className="px-4 py-2 rounded-xl bg-blue-600 hover:bg-blue-700 text-white text-sm font-semibold flex items-center gap-2"
          >
            <Plus size={16} /> Add Series
          </button>
        </div>
      </div>

      {statusMsg && (
        <div className="p-3 rounded-xl bg-emerald-50 dark:bg-emerald-950/40 border border-emerald-200 dark:border-emerald-900 text-emerald-700 dark:text-emerald-300 text-sm flex items-center justify-between">
          <span>{statusMsg}</span>
          <button onClick={() => setStatusMsg(null)}><X size={14} /></button>
        </div>
      )}
      {errorMsg && (
        <div className="p-3 rounded-xl bg-red-50 dark:bg-red-950/40 border border-red-200 dark:border-red-900 text-red-700 dark:text-red-300 text-sm flex items-center justify-between">
          <span className="flex items-center gap-2"><AlertTriangle size={15} /> {errorMsg}</span>
          <button onClick={() => setErrorMsg(null)}><X size={14} /></button>
        </div>
      )}

      {/* Main Split Layout */}
      <div className="grid grid-cols-1 lg:grid-cols-12 gap-6">
        {/* Left Sidebar: Series List */}
        <div className="lg:col-span-4 bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-2xl p-4 space-y-4">
          <div className="flex items-center gap-2">
            <div className="relative flex-1">
              <Search size={15} className="absolute left-3 top-2.5 text-zinc-400" />
              <input
                value={search}
                onChange={(e) => setSearch(e.target.value)}
                onKeyDown={(e) => e.key === 'Enter' && loadSeriesList()}
                placeholder="Search series..."
                className="w-full pl-9 pr-3 py-2 text-sm rounded-xl border border-zinc-200 dark:border-surface-700 bg-transparent text-zinc-900 dark:text-white"
              />
            </div>
            <button
              onClick={() => loadSeriesList()}
              className="px-3 py-2 rounded-xl bg-zinc-100 dark:bg-surface-800 text-xs font-medium text-zinc-700 dark:text-zinc-200"
            >
              Filter
            </button>
          </div>
          <label className="flex items-center gap-2 text-xs text-zinc-500">
            <input type="checkbox" checked={includeArchived} onChange={(e) => setIncludeArchived(e.target.checked)} />
            Show archived series
          </label>

          {loading ? (
            <div className="py-10 text-center text-zinc-400"><Loader2 className="animate-spin mx-auto" /></div>
          ) : seriesList.length === 0 ? (
            <div className="py-10 text-center text-sm text-zinc-500">No series found. Create one or import from TMDB.</div>
          ) : (
            <div className="space-y-2 max-h-[65vh] overflow-y-auto">
              {seriesList.map((sr) => (
                <button
                  key={sr.id}
                  onClick={() => setSelectedId(sr.id)}
                  className={`w-full text-left p-3 rounded-xl border transition-all flex items-center gap-3 ${
                    selectedId === sr.id
                      ? 'border-blue-500 bg-blue-50/50 dark:bg-blue-950/30'
                      : 'border-zinc-200 dark:border-surface-800 hover:bg-zinc-50 dark:hover:bg-surface-800/50'
                  }`}
                >
                  {sr.poster_url ? (
                    <img src={sr.poster_url} alt={sr.title} className="w-12 h-16 object-cover rounded-lg shrink-0" />
                  ) : (
                    <div className="w-12 h-16 rounded-lg bg-zinc-200 dark:bg-surface-800 flex items-center justify-center shrink-0">
                      <Film size={18} className="text-zinc-400" />
                    </div>
                  )}
                  <div className="min-w-0 flex-1">
                    <div className="font-semibold text-sm text-zinc-900 dark:text-white truncate">{sr.title}</div>
                    <div className="text-xs text-zinc-500">
                      {sr.season_count || 0} seasons • {sr.episode_count || 0} episodes
                    </div>
                    <div className="flex items-center gap-1.5 mt-1">
                      <span className={`text-[10px] px-2 py-0.5 rounded-full font-medium ${
                        sr.is_archived ? 'bg-zinc-200 text-zinc-700' :
                        sr.is_published ? 'bg-emerald-100 text-emerald-700 dark:bg-emerald-950 dark:text-emerald-300' :
                        'bg-amber-100 text-amber-700 dark:bg-amber-950 dark:text-amber-300'
                      }`}>
                        {sr.is_archived ? 'Archived' : sr.is_published ? 'Published' : 'Draft'}
                      </span>
                      {sr.content_kind === 'multipart_movie' && (
                        <span className="text-[10px] px-2 py-0.5 rounded-full bg-purple-100 text-purple-700 dark:bg-purple-950 dark:text-purple-300">
                          Multipart
                        </span>
                      )}
                    </div>
                  </div>
                </button>
              ))}
            </div>
          )}
        </div>

        {/* Right Panel: Selected Series Workspace */}
        <div className="lg:col-span-8 bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-2xl p-6 space-y-6">
          {!detail ? (
            <div className="py-20 text-center text-zinc-500">Select a series on the left or click "Add Series".</div>
          ) : (
            <>
              {/* Series Header */}
              <div className="flex flex-wrap items-start justify-between gap-4 border-b border-zinc-200 dark:border-surface-800 pb-4">
                <div>
                  <h2 className="text-xl font-bold text-zinc-900 dark:text-white">{detail.title}</h2>
                  <p className="text-xs text-zinc-500 mt-1">
                    {detail.release_year || 'Year N/A'} • {detail.content_rating} • {(detail.genres || []).join(', ')}
                  </p>
                </div>
                <div className="flex flex-wrap items-center gap-2">
                  {detail.tmdb_id && (
                    <button
                      onClick={async () => {
                        try {
                          await api.post(`/admin/series/${detail.id}/sync-tmdb`)
                          setStatusMsg('TMDB metadata synchronization started in background (preserving admin edits & video links)')
                        } catch {
                          setErrorMsg('Failed to start TMDB sync')
                        }
                      }}
                      className="px-3 py-1.5 rounded-xl border border-amber-300 dark:border-amber-800 text-xs font-semibold text-amber-700 dark:text-amber-300 flex items-center gap-1"
                    >
                      <RefreshCw size={13} /> Sync TMDB
                    </button>
                  )}
                  <button
                    onClick={handleToggleSeriesPublish}
                    className={`px-3 py-1.5 rounded-xl text-xs font-semibold flex items-center gap-1.5 ${
                      detail.is_published
                        ? 'bg-emerald-100 text-emerald-700 dark:bg-emerald-950 dark:text-emerald-300'
                        : 'bg-blue-600 text-white'
                    }`}
                  >
                    {detail.is_published ? <EyeOff size={14} /> : <Eye size={14} />}
                    {detail.is_published ? 'Unpublish' : 'Publish Series'}
                  </button>
                  <button
                    onClick={handleArchiveSeries}
                    className="px-3 py-1.5 rounded-xl border border-zinc-200 dark:border-surface-700 text-xs font-medium text-zinc-700 dark:text-zinc-300 flex items-center gap-1"
                  >
                    <Archive size={14} /> {detail.is_archived ? 'Restore' : 'Archive'}
                  </button>
                  <button
                    onClick={() => setConfirmDelete({ type: 'series', id: detail.id, label: detail.title })}
                    className="px-3 py-1.5 rounded-xl border border-red-200 dark:border-red-900 text-xs font-medium text-red-600 flex items-center gap-1"
                  >
                    <Trash2 size={14} /> Delete
                  </button>
                </div>
              </div>

              {/* Tabs */}
              <div className="flex items-center gap-2 border-b border-zinc-200 dark:border-surface-800 pb-2">
                {(['episodes', 'details', 'analytics'] as const).map((t) => (
                  <button
                    key={t}
                    onClick={() => setActiveTab(t)}
                    className={`px-4 py-2 rounded-xl text-xs font-semibold capitalize flex items-center gap-1.5 ${
                      activeTab === t
                        ? 'bg-zinc-900 text-white dark:bg-white dark:text-zinc-900'
                        : 'text-zinc-600 dark:text-zinc-400 hover:bg-zinc-100 dark:hover:bg-surface-800'
                    }`}
                  >
                    {t === 'analytics' && <BarChart3 size={14} />}
                    {t === 'episodes' ? 'Seasons & Episodes' : t === 'details' ? 'Series Metadata' : 'Analytics'}
                  </button>
                ))}
              </div>

              {/* TAB 1: Seasons & Episodes */}
              {activeTab === 'episodes' && (
                <div className="space-y-4">
                  {/* Season Selector */}
                  <div className="flex flex-wrap items-center justify-between gap-2">
                    <div className="flex flex-wrap items-center gap-2">
                      {(detail.seasons || []).map((sn: any) => (
                        <button
                          key={sn.id}
                          onClick={() => setSelectedSeasonId(sn.id)}
                          className={`px-3 py-1.5 rounded-xl text-xs font-semibold border ${
                            selectedSeasonId === sn.id
                              ? 'border-blue-600 bg-blue-600 text-white'
                              : 'border-zinc-200 dark:border-surface-700 text-zinc-700 dark:text-zinc-300'
                          }`}
                        >
                          S{sn.season_number}: {sn.title} ({sn.episode_count || 0})
                        </button>
                      ))}
                      <button
                        onClick={() => {
                          const nextNum = (detail.seasons?.length || 0) + 1
                          setNewSeason({ season_number: nextNum, title: `Season ${nextNum}`, description: '' })
                          setShowAddSeason(true)
                        }}
                        className="px-3 py-1.5 rounded-xl border border-dashed border-zinc-300 dark:border-surface-700 text-xs font-medium text-zinc-600 dark:text-zinc-400 flex items-center gap-1"
                      >
                        <Plus size={13} /> New Season
                      </button>
                    </div>

                    {activeSeason && (
                      <div className="flex items-center gap-2">
                        <button
                          onClick={() => setShowBulkUploader(true)}
                          className="px-4 py-2 rounded-xl bg-blue-600 hover:bg-blue-700 text-white text-xs font-semibold flex items-center gap-1.5"
                        >
                          <UploadCloud size={14} /> Bulk Upload Episodes
                        </button>
                        <button
                          onClick={() => handlePublishSeason(activeSeason.id, !activeSeason.is_published)}
                          className="px-3 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 text-xs font-medium text-zinc-700 dark:text-zinc-300"
                        >
                          {activeSeason.is_published ? 'Unpublish Season' : 'Publish Season'}
                        </button>
                        <button
                          onClick={() => setConfirmDelete({ type: 'season', id: activeSeason.id, label: activeSeason.title })}
                          className="p-2 rounded-xl border border-red-200 dark:border-red-900 text-red-500"
                          title="Delete Season"
                        >
                          <Trash2 size={14} />
                        </button>
                      </div>
                    )}
                  </div>

                  {/* Episode List */}
                  {!activeSeason ? (
                    <div className="py-10 text-center text-sm text-zinc-500 border border-dashed border-zinc-200 dark:border-surface-800 rounded-xl">
                      Create a season first, then click "Bulk Upload Episodes".
                    </div>
                  ) : (activeSeason.episodes || []).length === 0 ? (
                    <div className="py-10 text-center text-sm text-zinc-500 border border-dashed border-zinc-200 dark:border-surface-800 rounded-xl">
                      No episodes in {activeSeason.title} yet. Click "Bulk Upload Episodes" to upload multiple videos at once.
                    </div>
                  ) : (
                    <div className="space-y-2">
                      {activeSeason.episodes.map((ep: any, idx: number) => (
                        <div
                          key={ep.id}
                          className="p-3 rounded-xl border border-zinc-200 dark:border-surface-800 flex flex-wrap items-center justify-between gap-3"
                        >
                          <div className="flex items-center gap-3 min-w-0 flex-1">
                            <div className="flex flex-col">
                              <button
                                disabled={idx === 0}
                                onClick={() => handleMoveEpisode(activeSeason, idx, -1)}
                                className="text-zinc-400 hover:text-zinc-700 disabled:opacity-30"
                              >
                                <ArrowUp size={13} />
                              </button>
                              <button
                                disabled={idx === activeSeason.episodes.length - 1}
                                onClick={() => handleMoveEpisode(activeSeason, idx, 1)}
                                className="text-zinc-400 hover:text-zinc-700 disabled:opacity-30"
                              >
                                <ArrowDown size={13} />
                              </button>
                            </div>
                            <span className="w-10 h-10 rounded-lg bg-zinc-100 dark:bg-surface-800 flex items-center justify-center font-bold text-xs text-zinc-700 dark:text-zinc-300 shrink-0">
                              E{String(ep.episode_number).padStart(2, '0')}
                            </span>
                            <div className="min-w-0">
                              <div className="font-semibold text-sm text-zinc-900 dark:text-white truncate">{ep.title}</div>
                              <div className="text-xs text-zinc-500 flex items-center gap-2">
                                <span className="capitalize">Media: {ep.upload_status}</span>
                                <span>•</span>
                                <span>{ep.is_published ? 'Published' : 'Draft'}</span>
                                {!ep.can_publish && ep.publish_blockers?.length > 0 && (
                                  <span className="text-amber-600 dark:text-amber-400">({ep.publish_blockers[0]})</span>
                                )}
                              </div>
                            </div>
                          </div>

                          <div className="flex items-center gap-2">
                            <button
                              onClick={() => handlePublishEpisode(ep)}
                              className={`px-3 py-1.5 rounded-lg text-xs font-semibold ${
                                ep.is_published
                                  ? 'bg-emerald-100 text-emerald-700 dark:bg-emerald-950 dark:text-emerald-300'
                                  : 'bg-zinc-900 text-white dark:bg-white dark:text-zinc-900'
                              }`}
                            >
                              {ep.is_published ? 'Published' : 'Publish'}
                            </button>
                            <button
                              onClick={() => setEditingEpisode({ ...ep })}
                              className="p-1.5 rounded-lg border border-zinc-200 dark:border-surface-700 text-zinc-600 dark:text-zinc-300"
                              title="Edit Episode"
                            >
                              <Edit3 size={14} />
                            </button>
                            <button
                              onClick={() => setConfirmDelete({ type: 'episode', id: ep.id, label: `Ep ${ep.episode_number}: ${ep.title}` })}
                              className="p-1.5 rounded-lg border border-red-200 dark:border-red-900 text-red-500"
                              title="Delete Episode"
                            >
                              <Trash2 size={14} />
                            </button>
                          </div>
                        </div>
                      ))}
                    </div>
                  )}
                </div>
              )}

              {/* TAB 2: Series Metadata Editor */}
              {activeTab === 'details' && (
                <form onSubmit={handleSaveSeriesDetails} className="space-y-4">
                  <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                    <div>
                      <label className="block text-xs font-medium text-zinc-500 mb-1">Title</label>
                      <input
                        required
                        value={formSeries.title}
                        onChange={(e) => setFormSeries({ ...formSeries, title: e.target.value })}
                        className="w-full px-3 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 bg-transparent text-sm text-zinc-900 dark:text-white"
                      />
                    </div>
                    <div>
                      <label className="block text-xs font-medium text-zinc-500 mb-1">Canonical Content Type</label>
                      <select
                        value={formSeries.content_type || 'tv_series'}
                        onChange={(e) => {
                          const ct = e.target.value
                          setFormSeries({
                            ...formSeries,
                            content_type: ct,
                            content_kind: ct === 'multipart_content' ? 'multipart_movie' : 'series',
                          })
                        }}
                        className="w-full px-3 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 bg-white dark:bg-surface-900 text-sm text-zinc-900 dark:text-white"
                      >
                        <option value="tv_series">Television Series</option>
                        <option value="miniseries">Miniseries</option>
                        <option value="animated_series">Animated Series</option>
                        <option value="anime_series">Anime Series</option>
                        <option value="documentary_series">Documentary Series</option>
                        <option value="multipart_content">Multipart Entertainment</option>
                        <option value="tv_special">Television Special</option>
                      </select>
                    </div>
                    <div>
                      <label className="block text-xs font-medium text-zinc-500 mb-1">Tagline</label>
                      <input
                        value={formSeries.tagline || ''}
                        onChange={(e) => setFormSeries({ ...formSeries, tagline: e.target.value })}
                        placeholder="Optional tagline"
                        className="w-full px-3 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 bg-transparent text-sm text-zinc-900 dark:text-white"
                      />
                    </div>
                    <div>
                      <label className="block text-xs font-medium text-zinc-500 mb-1">Release Status</label>
                      <select
                        value={formSeries.status || 'Returning Series'}
                        onChange={(e) => setFormSeries({ ...formSeries, status: e.target.value })}
                        className="w-full px-3 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 bg-white dark:bg-surface-900 text-sm text-zinc-900 dark:text-white"
                      >
                        <option value="Returning Series">Returning Series (Ongoing)</option>
                        <option value="Ended">Ended</option>
                        <option value="In Production">In Production</option>
                        <option value="Planned">Planned</option>
                        <option value="Canceled">Canceled</option>
                      </select>
                    </div>
                    <div>
                      <label className="block text-xs font-medium text-zinc-500 mb-1">Streaming Quality Badge</label>
                      <select
                        value={formSeries.streaming_quality || '1080p'}
                        onChange={(e) => setFormSeries({ ...formSeries, streaming_quality: e.target.value })}
                        className="w-full px-3 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 bg-white dark:bg-surface-900 text-sm text-zinc-900 dark:text-white"
                      >
                        <option value="720p">720p HD</option>
                        <option value="1080p">1080p Full HD</option>
                        <option value="4K">4K UHD</option>
                      </select>
                    </div>
                    <div className="flex items-center pt-5">
                      <label className="flex items-center gap-2 text-xs font-medium text-zinc-700 dark:text-zinc-300">
                        <input
                          type="checkbox"
                          checked={Boolean(formSeries.is_premium)}
                          onChange={(e) => setFormSeries({ ...formSeries, is_premium: e.target.checked })}
                        />
                        Premium Series (Requires Gold / Diamond Tier)
                      </label>
                    </div>
                    <div>
                      <label className="block text-xs font-medium text-zinc-500 mb-1">Poster URL</label>
                      <input
                        value={formSeries.poster_url}
                        onChange={(e) => setFormSeries({ ...formSeries, poster_url: e.target.value })}
                        className="w-full px-3 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 bg-transparent text-sm text-zinc-900 dark:text-white"
                      />
                    </div>
                    <div>
                      <label className="block text-xs font-medium text-zinc-500 mb-1">Background Image URL</label>
                      <input
                        value={formSeries.background_url}
                        onChange={(e) => setFormSeries({ ...formSeries, background_url: e.target.value })}
                        className="w-full px-3 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 bg-transparent text-sm text-zinc-900 dark:text-white"
                      />
                    </div>
                    <div>
                      <label className="block text-xs font-medium text-zinc-500 mb-1">Release Year</label>
                      <input
                        type="number"
                        value={formSeries.release_year || ''}
                        onChange={(e) => setFormSeries({ ...formSeries, release_year: Number(e.target.value) })}
                        className="w-full px-3 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 bg-transparent text-sm text-zinc-900 dark:text-white"
                      />
                    </div>
                    <div>
                      <label className="block text-xs font-medium text-zinc-500 mb-1">Content Rating</label>
                      <select
                        value={formSeries.content_rating}
                        onChange={(e) => setFormSeries({ ...formSeries, content_rating: e.target.value })}
                        className="w-full px-3 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 bg-white dark:bg-surface-900 text-sm text-zinc-900 dark:text-white"
                      >
                        {RATING_OPTIONS.map(r => <option key={r} value={r}>{r}</option>)}
                      </select>
                    </div>
                  </div>

                  <div>
                    <label className="block text-xs font-medium text-zinc-500 mb-1">Description</label>
                    <textarea
                      rows={3}
                      value={formSeries.description}
                      onChange={(e) => setFormSeries({ ...formSeries, description: e.target.value })}
                      className="w-full px-3 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 bg-transparent text-sm text-zinc-900 dark:text-white"
                    />
                  </div>

                  <div>
                    <label className="block text-xs font-medium text-zinc-500 mb-1">Genres</label>
                    <div className="flex flex-wrap gap-1.5">
                      {GENRE_OPTIONS.map(g => {
                        const active = (formSeries.genres || []).includes(g)
                        return (
                          <button
                            type="button"
                            key={g}
                            onClick={() => setFormSeries({
                              ...formSeries,
                              genres: active ? formSeries.genres.filter((x: string) => x !== g) : [...(formSeries.genres || []), g]
                            })}
                            className={`px-2.5 py-1 rounded-lg text-xs border ${
                              active ? 'bg-blue-600 text-white border-blue-600' : 'border-zinc-200 dark:border-surface-700 text-zinc-600 dark:text-zinc-300'
                            }`}
                          >
                            {g}
                          </button>
                        )
                      })}
                    </div>
                  </div>

                  <div>
                    <label className="block text-xs font-medium text-zinc-500 mb-1">Languages</label>
                    <div className="flex flex-wrap gap-1.5">
                      {LANGUAGE_OPTIONS.map(l => {
                        const active = (formSeries.languages || []).includes(l)
                        return (
                          <button
                            type="button"
                            key={l}
                            onClick={() => setFormSeries({
                              ...formSeries,
                              languages: active ? formSeries.languages.filter((x: string) => x !== l) : [...(formSeries.languages || []), l]
                            })}
                            className={`px-2.5 py-1 rounded-lg text-xs border ${
                              active ? 'bg-zinc-900 text-white dark:bg-white dark:text-zinc-900' : 'border-zinc-200 dark:border-surface-700 text-zinc-600 dark:text-zinc-300'
                            }`}
                          >
                            {l}
                          </button>
                        )
                      })}
                    </div>
                  </div>

                  <div>
                    <label className="block text-xs font-medium text-zinc-500 mb-1">Cast & Crew</label>
                    <div className="flex gap-2 mb-2">
                      <input
                        value={castInput}
                        onChange={(e) => setCastInput(e.target.value)}
                        placeholder="Add person (e.g. Jane Doe - Director)"
                        className="flex-1 px-3 py-1.5 rounded-xl border border-zinc-200 dark:border-surface-700 bg-transparent text-xs text-zinc-900 dark:text-white"
                      />
                      <button
                        type="button"
                        onClick={() => {
                          if (!castInput.trim()) return
                          const [name, role] = castInput.split('-').map(s => s.trim())
                          setFormSeries({
                            ...formSeries,
                            cast_crew: [...(formSeries.cast_crew || []), { name, role: role || 'Cast' }]
                          })
                          setCastInput('')
                        }}
                        className="px-3 py-1.5 rounded-xl bg-zinc-100 dark:bg-surface-800 text-xs font-medium"
                      >
                        Add
                      </button>
                    </div>
                    <div className="flex flex-wrap gap-1.5">
                      {(formSeries.cast_crew || []).map((c: any, idx: number) => (
                        <span key={idx} className="px-2.5 py-1 rounded-lg bg-zinc-100 dark:bg-surface-800 text-xs flex items-center gap-1.5">
                          {c.name} ({c.role})
                          <button
                            type="button"
                            onClick={() => setFormSeries({
                              ...formSeries,
                              cast_crew: formSeries.cast_crew.filter((_: any, i: number) => i !== idx)
                            })}
                          >
                            <X size={12} />
                          </button>
                        </span>
                      ))}
                    </div>
                  </div>

                  <div className="flex justify-end">
                    <button type="submit" className="px-5 py-2 rounded-xl bg-blue-600 hover:bg-blue-700 text-white text-sm font-semibold">
                      Save Series Changes
                    </button>
                  </div>
                </form>
              )}

              {/* TAB 3: Series / Season / Episode Analytics */}
              {activeTab === 'analytics' && (
                <div className="space-y-5">
                  {!analytics ? (
                    <div className="py-10 text-center text-zinc-400">Loading analytics...</div>
                  ) : (
                    <>
                      <div className="grid grid-cols-2 sm:grid-cols-4 gap-3">
                        <div className="p-3 rounded-xl border border-zinc-200 dark:border-surface-800">
                          <div className="text-[11px] text-zinc-500">Series Views</div>
                          <div className="text-xl font-bold text-zinc-900 dark:text-white">{analytics.series_views}</div>
                        </div>
                        <div className="p-3 rounded-xl border border-zinc-200 dark:border-surface-800">
                          <div className="text-[11px] text-zinc-500">Unique Viewers</div>
                          <div className="text-xl font-bold text-zinc-900 dark:text-white">{analytics.unique_viewers}</div>
                        </div>
                        <div className="p-3 rounded-xl border border-zinc-200 dark:border-surface-800">
                          <div className="text-[11px] text-zinc-500">Watching Hours</div>
                          <div className="text-xl font-bold text-zinc-900 dark:text-white">{analytics.watching_hours}h</div>
                        </div>
                        <div className="p-3 rounded-xl border border-zinc-200 dark:border-surface-800">
                          <div className="text-[11px] text-zinc-500">Favorites / Failures</div>
                          <div className="text-xl font-bold text-zinc-900 dark:text-white">
                            {analytics.series_favorites} / <span className="text-red-500">{analytics.playback_failures}</span>
                          </div>
                        </div>
                      </div>

                      {(analytics.seasons || []).map((sn: any) => (
                        <div key={sn.season_id} className="border border-zinc-200 dark:border-surface-800 rounded-xl overflow-hidden">
                          <div className="px-4 py-2.5 bg-zinc-50 dark:bg-surface-950 flex items-center justify-between text-xs font-semibold">
                            <span>Season {sn.season_number}: {sn.title}</span>
                            <span>{sn.views} views • {sn.unique_viewers} viewers • {sn.watching_hours}h</span>
                          </div>
                          <div className="overflow-x-auto">
                            <table className="w-full text-xs">
                              <thead className="text-zinc-500 border-b border-zinc-200 dark:border-surface-800">
                                <tr>
                                  <th className="text-left p-2.5">Episode</th>
                                  <th className="text-right p-2.5">Views</th>
                                  <th className="text-right p-2.5">Hours</th>
                                  <th className="text-right p-2.5">Completion</th>
                                  <th className="text-right p-2.5">Drop-off</th>
                                  <th className="text-right p-2.5">Failures</th>
                                </tr>
                              </thead>
                              <tbody>
                                {(sn.episodes || []).map((ep: any) => (
                                  <tr key={ep.episode_id} className="border-b last:border-none border-zinc-100 dark:border-surface-800/60">
                                    <td className="p-2.5 font-medium">E{ep.episode_number}: {ep.title}</td>
                                    <td className="p-2.5 text-right">{ep.views}</td>
                                    <td className="p-2.5 text-right">{ep.watching_hours}h</td>
                                    <td className="p-2.5 text-right">{ep.completion_rate}%</td>
                                    <td className="p-2.5 text-right">{ep.drop_off_from_previous_pct}%</td>
                                    <td className="p-2.5 text-right text-red-500">{ep.playback_failures}</td>
                                  </tr>
                                ))}
                              </tbody>
                            </table>
                          </div>
                        </div>
                      ))}
                    </>
                  )}
                </div>
              )}
            </>
          )}
        </div>
      </div>

      {/* Create Series Modal */}
      {showCreateSeries && (
        <div className="fixed inset-0 z-50 bg-black/70 flex items-center justify-center p-4">
          <form onSubmit={handleCreateSeries} className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-2xl w-full max-w-lg p-6 space-y-4">
            <h3 className="text-lg font-bold text-zinc-900 dark:text-white">Create New Series</h3>
            <input
              required
              placeholder="Series Title"
              value={formSeries.title}
              onChange={(e) => setFormSeries({ ...formSeries, title: e.target.value })}
              className="w-full px-3 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 bg-transparent text-sm"
            />
            <textarea
              placeholder="Description"
              rows={3}
              value={formSeries.description}
              onChange={(e) => setFormSeries({ ...formSeries, description: e.target.value })}
              className="w-full px-3 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 bg-transparent text-sm"
            />
            <div className="grid grid-cols-2 gap-3">
              <input
                placeholder="Poster URL"
                value={formSeries.poster_url}
                onChange={(e) => setFormSeries({ ...formSeries, poster_url: e.target.value })}
                className="w-full px-3 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 bg-transparent text-sm"
              />
              <input
                placeholder="Background URL"
                value={formSeries.background_url}
                onChange={(e) => setFormSeries({ ...formSeries, background_url: e.target.value })}
                className="w-full px-3 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 bg-transparent text-sm"
              />
            </div>
            <div className="flex justify-end gap-2">
              <button type="button" onClick={() => setShowCreateSeries(false)} className="px-4 py-2 rounded-xl border text-sm">Cancel</button>
              <button type="submit" className="px-4 py-2 rounded-xl bg-blue-600 text-white text-sm font-semibold">Create</button>
            </div>
          </form>
        </div>
      )}

      {/* Create Season Modal */}
      {showAddSeason && (
        <div className="fixed inset-0 z-50 bg-black/70 flex items-center justify-center p-4">
          <form onSubmit={handleCreateSeason} className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-2xl w-full max-w-md p-6 space-y-4">
            <h3 className="text-lg font-bold text-zinc-900 dark:text-white">Create Season</h3>
            <div>
              <label className="block text-xs text-zinc-500 mb-1">Season Number</label>
              <input
                type="number"
                min={0}
                required
                value={newSeason.season_number}
                onChange={(e) => setNewSeason({ ...newSeason, season_number: Number(e.target.value) })}
                className="w-full px-3 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 bg-transparent text-sm"
              />
            </div>
            <div>
              <label className="block text-xs text-zinc-500 mb-1">Season Title</label>
              <input
                required
                value={newSeason.title}
                onChange={(e) => setNewSeason({ ...newSeason, title: e.target.value })}
                className="w-full px-3 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 bg-transparent text-sm"
              />
            </div>
            <div className="flex justify-end gap-2">
              <button type="button" onClick={() => setShowAddSeason(false)} className="px-4 py-2 rounded-xl border text-sm">Cancel</button>
              <button type="submit" className="px-4 py-2 rounded-xl bg-blue-600 text-white text-sm font-semibold">Create Season</button>
            </div>
          </form>
        </div>
      )}

      {/* Edit Episode Modal */}
      {editingEpisode && (
        <div className="fixed inset-0 z-50 bg-black/70 flex items-center justify-center p-4">
          <form onSubmit={handleSaveEpisodeEdit} className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-2xl w-full max-w-2xl max-h-[90vh] overflow-y-auto p-6 space-y-4">
            <h3 className="text-lg font-bold text-zinc-900 dark:text-white">
              Edit Episode {editingEpisode.episode_number}: {editingEpisode.title}
            </h3>
            <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
              <div>
                <label className="block text-xs text-zinc-500 mb-1">Episode #</label>
                <input
                  type="number"
                  min={1}
                  required
                  value={editingEpisode.episode_number}
                  onChange={(e) => setEditingEpisode({ ...editingEpisode, episode_number: e.target.value })}
                  className="w-full px-3 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 bg-transparent text-sm"
                />
              </div>
              <div className="sm:col-span-2">
                <label className="block text-xs text-zinc-500 mb-1">Title</label>
                <input
                  required
                  value={editingEpisode.title}
                  onChange={(e) => setEditingEpisode({ ...editingEpisode, title: e.target.value })}
                  className="w-full px-3 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 bg-transparent text-sm"
                />
              </div>
            </div>

            <textarea
              rows={2}
              placeholder="Episode Description"
              value={editingEpisode.description || ''}
              onChange={(e) => setEditingEpisode({ ...editingEpisode, description: e.target.value })}
              className="w-full px-3 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 bg-transparent text-sm"
            />

            <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
              <div>
                <label className="block text-xs text-zinc-500 mb-1">Air Date (YYYY-MM-DD)</label>
                <input
                  placeholder="2026-12-01"
                  value={editingEpisode.air_date || ''}
                  onChange={(e) => setEditingEpisode({ ...editingEpisode, air_date: e.target.value })}
                  className="w-full px-3 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 bg-transparent text-sm"
                />
              </div>
              <div>
                <label className="block text-xs text-zinc-500 mb-1">Duration (seconds)</label>
                <input
                  type="number"
                  placeholder="2520"
                  value={editingEpisode.duration || ''}
                  onChange={(e) => setEditingEpisode({ ...editingEpisode, duration: e.target.value })}
                  className="w-full px-3 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 bg-transparent text-sm"
                />
              </div>
              <div>
                <label className="block text-xs text-zinc-500 mb-1">Availability State</label>
                <select
                  value={editingEpisode.availability_override || 'auto'}
                  onChange={(e) => setEditingEpisode({ ...editingEpisode, availability_override: e.target.value })}
                  className="w-full px-3 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 bg-white dark:bg-surface-900 text-sm"
                >
                  <option value="auto">Auto (Derive from Stream & Air Date)</option>
                  <option value="coming_soon">Coming Soon (Scheduled)</option>
                  <option value="not_available">Not Yet Available (Metadata Only)</option>
                  <option value="temporarily_unavailable">Temporarily Unavailable</option>
                </select>
              </div>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
              <div>
                <label className="block text-xs text-zinc-500 mb-1">Direct Video / Cloudflare HLS Stream URL</label>
                <input
                  placeholder="https://.../manifest/video.m3u8 or .mp4"
                  value={editingEpisode.video_url || ''}
                  onChange={(e) => setEditingEpisode({ ...editingEpisode, video_url: e.target.value })}
                  className="w-full px-3 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 bg-transparent text-sm"
                />
              </div>
              <div>
                <label className="block text-xs text-zinc-500 mb-1">Still / Thumbnail Image URL</label>
                <input
                  placeholder="https://image.tmdb.org/..."
                  value={editingEpisode.thumbnail_url || ''}
                  onChange={(e) => setEditingEpisode({ ...editingEpisode, thumbnail_url: e.target.value })}
                  className="w-full px-3 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 bg-transparent text-sm"
                />
              </div>
            </div>

            {/* Playback Skip Markers (Skip Intro / Recap / Credits) */}
            <div className="p-3 rounded-xl border border-zinc-200 dark:border-surface-800 space-y-2">
              <div className="text-xs font-semibold text-zinc-700 dark:text-zinc-200">
                Playback Skip Markers (Seconds)
              </div>
              <div className="grid grid-cols-2 sm:grid-cols-5 gap-2">
                <div>
                  <label className="block text-[11px] text-zinc-500">Recap Start</label>
                  <input
                    type="number"
                    min={0}
                    value={editingEpisode.recap_start_sec ?? ''}
                    onChange={(e) => setEditingEpisode({ ...editingEpisode, recap_start_sec: e.target.value })}
                    className="w-full px-2 py-1.5 rounded-lg border border-zinc-200 dark:border-surface-700 bg-transparent text-xs"
                  />
                </div>
                <div>
                  <label className="block text-[11px] text-zinc-500">Recap End</label>
                  <input
                    type="number"
                    min={0}
                    value={editingEpisode.recap_end_sec ?? ''}
                    onChange={(e) => setEditingEpisode({ ...editingEpisode, recap_end_sec: e.target.value })}
                    className="w-full px-2 py-1.5 rounded-lg border border-zinc-200 dark:border-surface-700 bg-transparent text-xs"
                  />
                </div>
                <div>
                  <label className="block text-[11px] text-zinc-500">Intro Start</label>
                  <input
                    type="number"
                    min={0}
                    value={editingEpisode.intro_start_sec ?? ''}
                    onChange={(e) => setEditingEpisode({ ...editingEpisode, intro_start_sec: e.target.value })}
                    className="w-full px-2 py-1.5 rounded-lg border border-zinc-200 dark:border-surface-700 bg-transparent text-xs"
                  />
                </div>
                <div>
                  <label className="block text-[11px] text-zinc-500">Intro End</label>
                  <input
                    type="number"
                    min={0}
                    value={editingEpisode.intro_end_sec ?? ''}
                    onChange={(e) => setEditingEpisode({ ...editingEpisode, intro_end_sec: e.target.value })}
                    className="w-full px-2 py-1.5 rounded-lg border border-zinc-200 dark:border-surface-700 bg-transparent text-xs"
                  />
                </div>
                <div>
                  <label className="block text-[11px] text-zinc-500">Credits Start</label>
                  <input
                    type="number"
                    min={0}
                    value={editingEpisode.credits_start_sec ?? ''}
                    onChange={(e) => setEditingEpisode({ ...editingEpisode, credits_start_sec: e.target.value })}
                    className="w-full px-2 py-1.5 rounded-lg border border-zinc-200 dark:border-surface-700 bg-transparent text-xs"
                  />
                </div>
              </div>
            </div>

            <div className="flex flex-wrap items-center gap-4">
              <label className="flex items-center gap-2 text-xs text-zinc-600 dark:text-zinc-300">
                <input
                  type="checkbox"
                  checked={Boolean(editingEpisode.rights_verified)}
                  onChange={(e) => setEditingEpisode({ ...editingEpisode, rights_verified: e.target.checked })}
                />
                Rights & distribution check verified
              </label>
              <label className="flex items-center gap-2 text-xs text-zinc-600 dark:text-zinc-300">
                <input
                  type="checkbox"
                  checked={Boolean(editingEpisode.is_premium)}
                  onChange={(e) => setEditingEpisode({ ...editingEpisode, is_premium: e.target.checked })}
                />
                Premium Episode (Gold / Diamond Only)
              </label>
            </div>

            <div className="flex justify-end gap-2">
              <button type="button" onClick={() => setEditingEpisode(null)} className="px-4 py-2 rounded-xl border text-sm">Cancel</button>
              <button type="submit" className="px-4 py-2 rounded-xl bg-blue-600 text-white text-sm font-semibold">Save Episode</button>
            </div>
          </form>
        </div>
      )}

      {/* Safe Delete Confirmation Modal */}
      {confirmDelete && (
        <div className="fixed inset-0 z-50 bg-black/70 flex items-center justify-center p-4">
          <div className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-2xl w-full max-w-md p-6 space-y-4">
            <h3 className="text-lg font-bold text-red-600 flex items-center gap-2">
              <AlertTriangle size={18} /> Confirm Permanent Delete
            </h3>
            <p className="text-sm text-zinc-600 dark:text-zinc-300">
              Are you sure you want to delete <strong>{confirmDelete.label}</strong>? This action cannot be undone.
            </p>
            <div className="flex justify-end gap-2">
              <button onClick={() => setConfirmDelete(null)} className="px-4 py-2 rounded-xl border text-sm">Cancel</button>
              <button onClick={handleConfirmDelete} className="px-4 py-2 rounded-xl bg-red-600 text-white text-sm font-semibold">
                Delete Permanently
              </button>
            </div>
          </div>
        </div>
      )}

      {/* TMDB Complete Series Discovery & Import Modal */}
      {showTmdbModal && (
        <TmdbSeriesBrowserModal
          onClose={() => setShowTmdbModal(false)}
          onImported={async (importedId) => {
            await loadSeriesList()
            if (importedId) {
              setSelectedId(importedId)
              await loadSeriesDetail(importedId)
            }
          }}
        />
      )}

      {/* Bulk Uploader Modal */}
      {showBulkUploader && detail && activeSeason && (
        <BulkEpisodeUploader
          seriesId={detail.id}
          seasonId={activeSeason.id}
          seasonNumber={activeSeason.season_number}
          onClose={() => setShowBulkUploader(false)}
          onCompleted={() => loadSeriesDetail(detail.id)}
        />
      )}
    </div>
  )
}
