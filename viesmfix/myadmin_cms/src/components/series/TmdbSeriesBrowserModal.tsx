import React, { useEffect, useState } from 'react'
import { api } from '@/lib/api'
import {
  Search, Sparkles, X, Loader2, CheckCircle2, AlertTriangle,
  Download, PlayCircle, RotateCcw, StopCircle, Film, History
} from 'lucide-react'

interface Props {
  onClose: () => void
  onImported: (seriesId?: number) => void
}

const DISCOVERY_TABS = [
  { id: 'popular', label: 'Popular' },
  { id: 'trending', label: 'Trending' },
  { id: 'top_rated', label: 'Top Rated' },
  { id: 'on_the_air', label: 'On The Air' },
  { id: 'airing_today', label: 'Airing Today' },
  { id: 'korean', label: 'Korean' },
  { id: 'indian', label: 'Indian' },
  { id: 'turkish', label: 'Turkish' },
  { id: 'animation', label: 'Animation' },
]

const TMDB_TV_GENRES = [
  { id: '', label: 'All Genres' },
  { id: '10759', label: 'Action & Adventure' },
  { id: '16', label: 'Animation' },
  { id: '35', label: 'Comedy' },
  { id: '80', label: 'Crime' },
  { id: '18', label: 'Drama' },
  { id: '9648', label: 'Mystery' },
  { id: '10765', label: 'Sci-Fi & Fantasy' },
]

export default function TmdbSeriesBrowserModal({ onClose, onImported }: Props) {
  const [query, setQuery] = useState('')
  const [category, setCategory] = useState('popular')
  const [genre, setGenre] = useState('')
  const [year, setYear] = useState('')
  const [language, setLanguage] = useState('')
  const [results, setResults] = useState<any[]>([])
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState<string | null>(null)

  const [preview, setPreview] = useState<any | null>(null)
  const [importJob, setImportJob] = useState<any | null>(null)
  const [includeSpecials, setIncludeSpecials] = useState(false)
  const [overwriteAdminEdits, setOverwriteAdminEdits] = useState(false)
  const [showLogs, setShowLogs] = useState(false)
  const [syncLogs, setSyncLogs] = useState<any[]>([])

  const loadDiscovery = async (cat = category) => {
    setLoading(true)
    setError(null)
    try {
      const hasCustomFilters = Boolean(genre || year || language)
      const res = await api.get('/admin/series/tmdb/discover', {
        params: hasCustomFilters
          ? {
              genre: genre || undefined,
              year: year ? Number(year) : undefined,
              original_language: language || undefined,
            }
          : { category: cat },
      })
      setResults(res.data?.results || [])
    } catch (err: any) {
      setError(err?.response?.data?.detail || 'Failed to discover TMDB TV series')
    } finally {
      setLoading(false)
    }
  }

  const handleSearch = async () => {
    if (!query.trim()) {
      loadDiscovery()
      return
    }
    setLoading(true)
    setError(null)
    try {
      const res = await api.get('/admin/series/tmdb/search', {
        params: { q: query.trim(), year: year ? Number(year) : undefined },
      })
      setResults(res.data?.results || [])
    } catch (err: any) {
      setError(err?.response?.data?.detail || 'TMDB search failed')
    } finally {
      setLoading(false)
    }
  }

  const openPreview = async (tmdbId: number) => {
    setLoading(true)
    setError(null)
    setImportJob(null)
    try {
      const res = await api.get(`/admin/series/tmdb/tv/${tmdbId}`)
      setPreview(res.data)
    } catch (err: any) {
      const msg = err?.response?.data?.error || err?.response?.data?.detail || err?.message
      setError(typeof msg === 'string' ? msg : 'Failed to load TMDB series details')
    } finally {
      setLoading(false)
    }
  }

  const startCompleteImport = async () => {
    if (!preview) return
    setError(null)
    try {
      const res = await api.post(`/admin/series/tmdb/tv/${preview.tmdb_id}/import-complete`, {
        include_specials: includeSpecials,
        overwrite_admin_edits: overwriteAdminEdits,
      })
      setImportJob(res.data?.job)
    } catch (err: any) {
      setError(err?.response?.data?.detail || 'Failed to start complete series import')
    }
  }

  const cancelImport = async () => {
    if (!importJob) return
    const res = await api.post(`/admin/series/tmdb/import-jobs/${importJob.id}/cancel`)
    setImportJob(res.data?.job)
  }

  const retryFailed = async () => {
    if (!importJob) return
    const res = await api.post(`/admin/series/tmdb/import-jobs/${importJob.id}/retry`)
    setImportJob(res.data?.job)
  }

  const loadSyncLogs = async () => {
    setShowLogs(true)
    try {
      const res = await api.get('/admin/series/sync-logs')
      setSyncLogs(res.data?.logs || [])
    } catch {
      setSyncLogs([])
    }
  }

  useEffect(() => {
    loadDiscovery('popular')
  }, [])

  useEffect(() => {
    if (!importJob || importJob.status !== 'running') return
    const timer = setInterval(async () => {
      try {
        const res = await api.get(`/admin/series/tmdb/import-jobs/${importJob.id}`)
        const job = res.data?.job
        setImportJob(job)
        if (job && job.status !== 'running') {
          clearInterval(timer)
          if (job.status === 'completed' || job.status === 'partial_failure') {
            onImported(job.series_id)
          }
        }
      } catch {
        clearInterval(timer)
      }
    }, 1000)
    return () => clearInterval(timer)
  }, [importJob?.id, importJob?.status])

  const progressPct = importJob?.total_seasons
    ? Math.round((importJob.completed_seasons / importJob.total_seasons) * 100)
    : 0

  return (
    <div className="fixed inset-0 z-50 bg-black/75 backdrop-blur-sm flex items-center justify-center p-4">
      <div className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-2xl w-full max-w-5xl max-h-[90vh] flex flex-col overflow-hidden shadow-2xl">
        {/* Header */}
        <div className="px-6 py-4 border-b border-zinc-200 dark:border-surface-800 flex items-center justify-between">
          <div>
            <h3 className="text-lg font-bold text-zinc-900 dark:text-white flex items-center gap-2">
              <Sparkles size={18} className="text-amber-500" /> TMDB TV Series Discovery & Complete Import
            </h3>
            <p className="text-xs text-zinc-500 dark:text-zinc-400">
              TMDB supplies series, season, episode, cast, and artwork metadata. Episodes remain Draft until playable Cloudflare/authorized videos are uploaded.
            </p>
          </div>
          <div className="flex items-center gap-2">
            <button
              onClick={loadSyncLogs}
              className="px-3 py-1.5 rounded-xl border border-zinc-200 dark:border-surface-700 text-xs font-medium flex items-center gap-1.5 text-zinc-700 dark:text-zinc-300"
            >
              <History size={14} /> Import History
            </button>
            <button onClick={onClose} className="p-2 rounded-lg hover:bg-zinc-100 dark:hover:bg-surface-800">
              <X size={18} />
            </button>
          </div>
        </div>

        {/* Body */}
        <div className="flex-1 overflow-y-auto p-6 space-y-5">
          {error && (
            <div className="p-3 rounded-xl bg-red-50 dark:bg-red-950/40 border border-red-200 dark:border-red-900 text-red-700 dark:text-red-300 text-sm flex items-center gap-2">
              <AlertTriangle size={16} /> {error}
            </div>
          )}

          {showLogs ? (
            <div className="space-y-3">
              <div className="flex items-center justify-between">
                <h4 className="font-bold text-sm text-zinc-900 dark:text-white">Recent TMDB Import & Sync Logs</h4>
                <button onClick={() => setShowLogs(false)} className="text-xs text-blue-600 font-semibold">Back to Browser</button>
              </div>
              {syncLogs.length === 0 ? (
                <div className="text-sm text-zinc-500 py-8 text-center">No import logs recorded yet.</div>
              ) : (
                <div className="space-y-2">
                  {syncLogs.map((log) => (
                    <div key={log.id} className="p-3 rounded-xl border border-zinc-200 dark:border-surface-800 flex items-center justify-between text-xs">
                      <div>
                        <span className="font-semibold">TMDB #{log.tmdb_id}</span> • {log.sync_mode} •{' '}
                        +{log.seasons_added} seasons, +{log.episodes_added} eps, {log.episodes_updated} updated
                      </div>
                      <span className={`px-2 py-0.5 rounded-full font-medium ${log.status === 'success' ? 'bg-emerald-100 text-emerald-700' : 'bg-amber-100 text-amber-700'}`}>
                        {log.status}
                      </span>
                    </div>
                  ))}
                </div>
              )}
            </div>
          ) : !preview ? (
            <>
              {/* Search & Filters */}
              <div className="grid grid-cols-1 md:grid-cols-12 gap-2">
                <div className="md:col-span-5 relative">
                  <Search size={15} className="absolute left-3 top-2.5 text-zinc-400" />
                  <input
                    value={query}
                    onChange={(e) => setQuery(e.target.value)}
                    onKeyDown={(e) => e.key === 'Enter' && handleSearch()}
                    placeholder="Search TMDB TV series..."
                    className="w-full pl-9 pr-3 py-2 text-sm rounded-xl border border-zinc-200 dark:border-surface-700 bg-transparent text-zinc-900 dark:text-white"
                  />
                </div>
                <select
                  value={genre}
                  onChange={(e) => setGenre(e.target.value)}
                  className="md:col-span-2 px-3 py-2 text-xs rounded-xl border border-zinc-200 dark:border-surface-700 bg-white dark:bg-surface-900"
                >
                  {TMDB_TV_GENRES.map((g) => <option key={g.id} value={g.id}>{g.label}</option>)}
                </select>
                <input
                  type="number"
                  placeholder="Year"
                  value={year}
                  onChange={(e) => setYear(e.target.value)}
                  className="md:col-span-2 px-3 py-2 text-xs rounded-xl border border-zinc-200 dark:border-surface-700 bg-transparent"
                />
                <input
                  placeholder="Lang (en, ko, tr)"
                  value={language}
                  onChange={(e) => setLanguage(e.target.value)}
                  className="md:col-span-2 px-3 py-2 text-xs rounded-xl border border-zinc-200 dark:border-surface-700 bg-transparent"
                />
                <button
                  onClick={handleSearch}
                  className="md:col-span-1 px-3 py-2 rounded-xl bg-blue-600 text-white text-xs font-semibold"
                >
                  Go
                </button>
              </div>

              {/* Discovery Category Pills */}
              <div className="flex flex-wrap gap-1.5">
                {DISCOVERY_TABS.map((t) => (
                  <button
                    key={t.id}
                    onClick={() => { setCategory(t.id); setQuery(''); loadDiscovery(t.id) }}
                    className={`px-3 py-1.5 rounded-xl text-xs font-medium border ${
                      category === t.id && !query
                        ? 'bg-zinc-900 text-white border-zinc-900 dark:bg-white dark:text-zinc-900'
                        : 'border-zinc-200 dark:border-surface-700 text-zinc-600 dark:text-zinc-300'
                    }`}
                  >
                    {t.label}
                  </button>
                ))}
              </div>

              {loading ? (
                <div className="py-16 text-center"><Loader2 className="animate-spin mx-auto text-blue-500" /></div>
              ) : (
                <div className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 gap-4">
                  {results.map((item) => (
                    <button
                      key={item.tmdb_id}
                      onClick={() => openPreview(item.tmdb_id)}
                      className="text-left rounded-xl border border-zinc-200 dark:border-surface-800 hover:border-blue-500 overflow-hidden bg-zinc-50 dark:bg-surface-950 transition-all"
                    >
                      {item.poster_url ? (
                        <img src={item.poster_url} alt={item.title} className="w-full h-48 object-cover" />
                      ) : (
                        <div className="w-full h-48 flex items-center justify-center bg-zinc-200 dark:bg-surface-800">
                          <Film className="text-zinc-400" />
                        </div>
                      )}
                      <div className="p-2.5">
                        <div className="font-semibold text-xs text-zinc-900 dark:text-white truncate">{item.title}</div>
                        <div className="text-[11px] text-zinc-500 mt-0.5">
                          {item.release_year || 'N/A'} • ★ {Number(item.vote_average || 0).toFixed(1)}
                        </div>
                      </div>
                    </button>
                  ))}
                </div>
              )}
            </>
          ) : (
            /* Series Preview + Complete Import */
            <div className="space-y-5">
              <div className="flex flex-col md:flex-row gap-5">
                {preview.poster_url && (
                  <img src={preview.poster_url} alt={preview.title} className="w-36 h-52 object-cover rounded-xl shrink-0" />
                )}
                <div className="flex-1 space-y-2">
                  <div className="flex flex-wrap items-center gap-2">
                    <h4 className="text-xl font-bold text-zinc-900 dark:text-white">{preview.title}</h4>
                    {preview.already_imported && (
                      <span className="px-2.5 py-0.5 rounded-full text-xs font-semibold bg-amber-100 text-amber-800">
                        Already in CMS (ID #{preview.existing_series_id})
                      </span>
                    )}
                  </div>
                  <div className="text-xs text-zinc-500">
                    {preview.release_year || 'N/A'} • {preview.content_rating} • {preview.number_of_seasons} Seasons • {preview.number_of_episodes} Episodes • ★ {Number(preview.vote_average || 0).toFixed(1)}
                  </div>
                  <p className="text-sm text-zinc-600 dark:text-zinc-300">{preview.description}</p>
                  <div className="flex flex-wrap gap-1.5 pt-1">
                    {(preview.genres || []).map((g: string) => (
                      <span key={g} className="px-2 py-0.5 rounded-lg bg-zinc-100 dark:bg-surface-800 text-xs">{g}</span>
                    ))}
                  </div>
                  {preview.trailer_url && (
                    <a
                      href={preview.trailer_url}
                      target="_blank"
                      rel="noreferrer"
                      className="inline-flex items-center gap-1.5 text-xs font-semibold text-blue-600 pt-1"
                    >
                      <PlayCircle size={14} /> Watch TMDB Trailer
                    </a>
                  )}
                </div>
              </div>

              {/* Seasons Preview */}
              <div className="border border-zinc-200 dark:border-surface-800 rounded-xl p-4 space-y-2">
                <div className="text-xs font-semibold text-zinc-700 dark:text-zinc-300">
                  Seasons Found on TMDB ({(preview.seasons || []).length})
                </div>
                <div className="grid grid-cols-2 sm:grid-cols-4 gap-2 max-h-40 overflow-y-auto">
                  {(preview.seasons || []).map((s: any) => (
                    <div key={s.season_number} className="p-2 rounded-lg bg-zinc-50 dark:bg-surface-950 text-xs">
                      <div className="font-semibold truncate">{s.title}</div>
                      <div className="text-zinc-500">{s.episode_count} episodes</div>
                    </div>
                  ))}
                </div>
              </div>

              {/* Import Options */}
              <div className="flex flex-wrap gap-4 text-xs text-zinc-600 dark:text-zinc-300">
                <label className="flex items-center gap-2">
                  <input type="checkbox" checked={includeSpecials} onChange={(e) => setIncludeSpecials(e.target.checked)} />
                  Include Specials (Season 0)
                </label>
                <label className="flex items-center gap-2">
                  <input type="checkbox" checked={overwriteAdminEdits} onChange={(e) => setOverwriteAdminEdits(e.target.checked)} />
                  Overwrite administrator-edited fields
                </label>
              </div>

              {/* Live Import Job Progress */}
              {importJob && (
                <div className="p-4 rounded-xl bg-zinc-50 dark:bg-surface-950 border border-zinc-200 dark:border-surface-800 space-y-2">
                  <div className="flex items-center justify-between text-xs font-semibold">
                    <span>
                      Status: <span className="uppercase">{importJob.status}</span> • Seasons: {importJob.completed_seasons}/{importJob.total_seasons} • Episodes: {importJob.imported_episodes}
                    </span>
                    <span>{progressPct}%</span>
                  </div>
                  <div className="h-2 rounded-full bg-zinc-200 dark:bg-surface-800 overflow-hidden">
                    <div className="h-full bg-emerald-600 transition-all" style={{ width: `${progressPct}%` }} />
                  </div>
                  {importJob.failed_seasons?.length > 0 && (
                    <div className="text-xs text-red-500">
                      Failed seasons: {importJob.failed_seasons.map((f: any) => `S${f.season_number}`).join(', ')}
                    </div>
                  )}
                </div>
              )}
            </div>
          )}
        </div>

        {/* Footer */}
        {preview && !showLogs && (
          <div className="px-6 py-4 border-t border-zinc-200 dark:border-surface-800 flex items-center justify-between">
            <button onClick={() => setPreview(null)} className="px-4 py-2 rounded-xl border text-sm">
              Back to Results
            </button>
            <div className="flex items-center gap-2">
              {importJob?.status === 'running' && (
                <button
                  onClick={cancelImport}
                  className="px-4 py-2 rounded-xl border border-red-300 text-red-600 text-sm font-semibold flex items-center gap-1.5"
                >
                  <StopCircle size={15} /> Cancel
                </button>
              )}
              {(importJob?.status === 'partial_failure' || importJob?.status === 'failed') && (
                <button
                  onClick={retryFailed}
                  className="px-4 py-2 rounded-xl border border-amber-300 text-amber-700 text-sm font-semibold flex items-center gap-1.5"
                >
                  <RotateCcw size={15} /> Retry Failed
                </button>
              )}
              <button
                disabled={importJob?.status === 'running'}
                onClick={startCompleteImport}
                className="px-5 py-2.5 rounded-xl bg-emerald-600 hover:bg-emerald-700 disabled:opacity-50 text-white text-sm font-bold flex items-center gap-2"
              >
                {importJob?.status === 'running' ? <Loader2 size={15} className="animate-spin" /> : <Download size={15} />}
                IMPORT COMPLETE SERIES
              </button>
            </div>
          </div>
        )}
      </div>
    </div>
  )
}
