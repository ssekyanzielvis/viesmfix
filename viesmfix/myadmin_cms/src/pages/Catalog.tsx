import React, { useEffect, useRef, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { api } from '@/lib/api'
import {
  Film, Upload, Search, RefreshCw, Loader2, Plus,
  Download, Sparkles, X, ChevronRight, AlertCircle, CheckCircle2, Edit3
} from 'lucide-react'
import MovieUploadWizard from '@/components/catalog/MovieUploadWizard'

interface Movie {
  id: number; title: string; release_year: number; duration_minutes: number
  rating: string; is_premium: boolean; views: number; cloudflare_image_id: string | null
}

interface TmdbResult {
  tmdb_id: number; title: string; release_date: string; overview: string
  poster_url: string; vote_average: number; popularity: number
}

interface ContentForm {
  id: string; title: string; overview: string; tagline: string
  release_date: string; runtime: string; vote_average: string
  poster_path: string; backdrop_path: string; genres: string
  original_language: string; is_premium: boolean; tmdb_id: string
  tags: string; streaming_quality: string; watch_status: string; categories: string[]; country: string
}

const EMPTY_FORM: ContentForm = {
  id: '', title: '', overview: '', tagline: '', release_date: '',
  runtime: '', vote_average: '', poster_path: '', backdrop_path: '',
  genres: '', original_language: 'en', is_premium: false, tmdb_id: '',
  tags: '', streaming_quality: '1080p', watch_status: 'available', categories: [], country: ''
}

export default function Catalog() {
  const navigate = useNavigate()
  const [entityType, setEntityType] = useState<'movies'|'tv'|'actors'>('movies')
  const [items, setItems] = useState<any[]>([])
  const [selectedIds, setSelectedIds] = useState<string[]>([])
  const [loading, setLoading] = useState(true)
  const [search, setSearch] = useState('')
  const [uploadProgress, setUploadProgress] = useState<{ [id: number]: number }>({})
  const [success, setSuccess] = useState('')

  // Add Content Modal state
  const [showModal, setShowModal] = useState(false)
  const [modalStep, setModalStep] = useState<'search'|'form'>('search')
  const [tmdbQuery, setTmdbQuery] = useState('')
  const [tmdbResults, setTmdbResults] = useState<TmdbResult[]>([])
  const [tmdbSearching, setTmdbSearching] = useState(false)
  const [tmdbAvailable, setTmdbAvailable] = useState(true)
  const [tmdbSearchMsg, setTmdbSearchMsg] = useState('')
  const [importingId, setImportingId] = useState<number|null>(null)
  const [form, setForm] = useState<ContentForm>(EMPTY_FORM)
  const [aiGenerating, setAiGenerating] = useState(false)
  const [saving, setSaving] = useState(false)
  const [formError, setFormError] = useState('')
  const [availableCategories, setAvailableCategories] = useState<any[]>([])
  const [autoTagging, setAutoTagging] = useState(false)
  const searchInputRef = useRef<HTMLInputElement>(null)

  useEffect(() => {
    // Fetch categories for the multi-select
    api.get('/categories').then(res => {
      setAvailableCategories(res.data || [])
    }).catch(err => console.error("Failed to fetch categories", err))
  }, [])

  const load = async () => {
    setLoading(true)
    try {
      let endpoint = '/catalog/movies'
      if (entityType === 'tv') endpoint = '/catalog/tv-series'
      if (entityType === 'actors') endpoint = '/catalog/actors'
      const r = await api.get(endpoint, { params: { search, limit: 50 } })
      setItems(Array.isArray(r.data) ? r.data : r.data?.movies ?? [])
      setSelectedIds([])
    } catch { setItems([]) } finally { setLoading(false) }
  }

  useEffect(() => { load() }, [search, entityType])

  const toggleSelect = (id: string) =>
    setSelectedIds(prev => prev.includes(id) ? prev.filter(x => x !== id) : [...prev, id])
  const selectAll = () =>
    setSelectedIds(selectedIds.length === items.length ? [] : items.map(i => i.id.toString()))

  const handleBulkAction = async (action: 'publish' | 'archive' | 'delete') => {
    try {
      await api.post(`/admin/catalog/bulk/${entityType === 'tv' ? 'tv' : entityType}`, { ids: selectedIds, action })
      setSuccess(`Successfully applied bulk ${action} to ${selectedIds.length} items`)
      setTimeout(() => setSuccess(''), 4000); load()
    } catch {
      setSuccess('Failed to apply bulk action'); setTimeout(() => setSuccess(''), 4000)
    }
  }

  const handleUpload = async (movieId: number, file: File) => {
    setUploadProgress(prev => ({ ...prev, [movieId]: 0 }))
    const formData = new FormData()
    formData.append('movie_id', movieId.toString())
    formData.append('enable_watermark', 'false')
    formData.append('file', file)
    try {
      await api.post('/admin/catalog/upload-video', formData, {
        headers: { 'Content-Type': 'multipart/form-data' },
        onUploadProgress: (ev) => {
          if (ev.total) setUploadProgress(prev => ({ ...prev, [movieId]: Math.round((ev.loaded * 100) / ev.total!) }))
        }
      })
      setSuccess(`Upload & Transcode queued for movie #${movieId}`)
      setTimeout(() => setSuccess(''), 4000)
    } catch {
      setSuccess('Failed to upload video'); setTimeout(() => setSuccess(''), 4000)
    } finally {
      setUploadProgress(prev => { const n = { ...prev }; delete n[movieId]; return n })
    }
  }

  // ── Import Metadata ──────────────────────────────────────────────────────────

  const openModal = () => {
    setForm(EMPTY_FORM); setTmdbQuery(''); setTmdbResults([])
    setTmdbSearchMsg(''); setModalStep('search'); setFormError('')
    setShowModal(true)
    setTimeout(() => searchInputRef.current?.focus(), 100)
  }

  const searchTmdb = async () => {
    if (!tmdbQuery.trim()) return
    setTmdbSearching(true); setTmdbResults([]); setTmdbSearchMsg('')
    try {
      const r = await api.get('/admin/catalog/tmdb-search', { params: { query: tmdbQuery } })
      setTmdbAvailable(r.data.tmdb_available ?? true)
      setTmdbResults(r.data.results ?? [])
      if ((r.data.results ?? []).length === 0) {
        setTmdbSearchMsg(r.data.message || 'No results found on TMDB. Fill in the details manually below.')
      }
    } catch {
      setTmdbAvailable(false)
      setTmdbSearchMsg('TMDB is unavailable. Enter content details manually.')
    } finally { setTmdbSearching(false) }
  }

  const importFromTmdb = async (tmdbId: number) => {
    setImportingId(tmdbId)
    try {
      const r = await api.get(`/admin/catalog/tmdb-import/${tmdbId}`)
      const d = r.data
      const genreNames = (d.genres || []).map((g: any) => g.name).join(', ')
      setForm({
        id: String(d.tmdb_id || ''),
        title: d.title || '',
        overview: d.overview || '',
        tagline: d.tagline || '',
        release_date: d.release_date || '',
        runtime: String(d.runtime || ''),
        vote_average: String(d.vote_average || ''),
        poster_path: d.poster_path || '',
        backdrop_path: d.backdrop_path || '',
        genres: genreNames,
        original_language: d.original_language || 'en',
        is_premium: false,
        tmdb_id: String(d.tmdb_id || ''),
        tags: '',
        streaming_quality: '1080p',
        watch_status: 'available',
        categories: [],
        country: d.origin_country && d.origin_country.length > 0 ? d.origin_country[0] : ''
      })
      setModalStep('form')
    } catch (e: any) {
      setTmdbSearchMsg(`Failed to import metadata: ${e?.response?.data?.detail || e?.message}`)
    } finally { setImportingId(null) }
  }

  const enterManually = () => {
    setForm(EMPTY_FORM); setModalStep('form')
  }

  const aiAssist = async () => {
    if (!form.title) { setFormError('Enter a title first for AI to generate a description.'); return }
    setAiGenerating(true); setFormError('')
    try {
      const r = await api.post('/ai/generate-description', { title: form.title, genres: form.genres })
      setForm(prev => ({ ...prev, overview: r.data?.description || r.data?.text || prev.overview }))
    } catch {
      setFormError('AI assist unavailable. Write the overview manually.')
    } finally { setAiGenerating(false) }
  }

  const handleAutoTag = async () => {
    if (!form.title) { setFormError('Enter a title first to auto-tag.'); return }
    setAutoTagging(true)
    try {
      const r = await api.post('/ai/auto-tag', { title: form.title, overview: form.overview })
      const tags = Array.isArray(r.data?.tags) ? r.data.tags.join(', ') : (r.data?.tags || '')
      const suggestedCats = r.data?.suggested_categories || []
      
      // Match suggested categories to available category IDs
      const matchedCatIds: string[] = []
      availableCategories.forEach(cat => {
        if (suggestedCats.some((sc: string) => sc.toLowerCase() === cat.name.toLowerCase())) {
          matchedCatIds.push(cat.id.toString())
        }
      })

      setForm(prev => ({
        ...prev,
        tags: prev.tags ? `${prev.tags}, ${tags}` : tags,
        categories: [...new Set([...prev.categories, ...matchedCatIds])]
      }))
      setSuccess('Auto-tagging applied!')
      setTimeout(() => setSuccess(''), 3000)
    } catch {
      setFormError('Failed to generate tags.')
    } finally { setAutoTagging(false) }
  }

  const saveContent = async () => {
    if (!form.title.trim()) { setFormError('Title is required.'); return }
    setSaving(true); setFormError('')
    try {
      const genres = form.genres
        ? form.genres.split(',').map((g, i) => ({ id: i + 1, name: g.trim() }))
        : []
      const payload = {
        id: form.id ? Number(form.id) : Math.floor(Math.random() * 900000) + 100000,
        title: form.title,
        overview: form.overview || null,
        poster_path: form.poster_path || null,
        backdrop_path: form.backdrop_path || null,
        release_date: form.release_date || null,
        vote_average: form.vote_average ? parseFloat(form.vote_average) : null,
        vote_count: null,
        popularity: null,
        genres: genres.length ? genres : null,
        runtime: form.runtime ? parseInt(form.runtime) : null,
        tags: form.tags,
        streaming_quality: form.streaming_quality,
        watch_status: form.watch_status,
        country: form.country,
        category_ids: form.categories
      }
      await api.post('/admin/catalog/movies', payload)
      setSuccess(`"${form.title}" added to catalog successfully!`)
      setTimeout(() => setSuccess(''), 5000)
      setShowModal(false); load()
    } catch (e: any) {
      setFormError(e?.response?.data?.detail || 'Failed to save. Check all fields and try again.')
    } finally { setSaving(false) }
  }

  // ── Render ────────────────────────────────────────────────────────────────────

  return (
    <div className="space-y-5 animate-fade-in">
      {/* Header */}
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-xl font-bold text-surface-50">Content Catalog</h2>
          <p className="text-sm text-surface-400">{items.length} items loaded — platform data only</p>
        </div>
        <div className="flex gap-2">
          <button onClick={load} className="btn-ghost"><RefreshCw size={14} />Refresh</button>
          <button onClick={() => navigate('/content/create')} className="btn-primary"><Plus size={14} />Add Content</button>
        </div>
      </div>

      {success && (
        <div className="px-4 py-3 rounded-lg bg-emerald-500/10 border border-emerald-500/25 text-emerald-400 text-sm animate-slide-up flex items-center gap-2">
          <CheckCircle2 size={14} /> {success}
        </div>
      )}

      {/* Search & Tabs */}
      <div className="flex items-center justify-between">
        <div className="flex items-center gap-4">
          <div className="relative w-72">
            <Search size={14} className="absolute left-3 top-1/2 -translate-y-1/2 text-surface-500" />
            <input className="input-field pl-9" placeholder={`Search ${entityType}…`} value={search} onChange={e => setSearch(e.target.value)} />
          </div>
          {selectedIds.length > 0 && (
            <div className="flex items-center gap-2 bg-surface-800 px-3 py-1.5 rounded-lg border border-primary-500/30 animate-fade-in">
              <span className="text-sm font-medium text-primary-400">{selectedIds.length} selected</span>
              <div className="w-px h-4 bg-surface-700 mx-1"></div>
              <button onClick={() => handleBulkAction('publish')} className="text-xs font-medium text-emerald-400 hover:text-emerald-300 px-2 py-1 rounded hover:bg-emerald-400/10 transition-colors">Publish</button>
              <button onClick={() => handleBulkAction('archive')} className="text-xs font-medium text-amber-400 hover:text-amber-300 px-2 py-1 rounded hover:bg-amber-400/10 transition-colors">Archive</button>
              <button onClick={() => handleBulkAction('delete')} className="text-xs font-medium text-red-400 hover:text-red-300 px-2 py-1 rounded hover:bg-red-400/10 transition-colors">Delete</button>
            </div>
          )}
        </div>
        <div className="flex bg-surface-800/50 p-1 rounded-lg border border-surface-700/50">
          {(['movies', 'tv', 'actors'] as const).map(type => (
            <button key={type} onClick={() => setEntityType(type)}
              className={`px-4 py-1.5 text-sm font-medium rounded-md capitalize transition-colors ${entityType === type ? 'bg-primary-500/20 text-primary-400' : 'text-surface-400 hover:text-surface-200'}`}>
              {type}
            </button>
          ))}
        </div>
      </div>

      {/* Table */}
      <div className="glass-card overflow-hidden">
        {loading ? (
          <div className="flex items-center justify-center py-20 text-surface-500">
            <Loader2 size={24} className="animate-spin mr-3" /> Loading catalog…
          </div>
        ) : (
          <table className="data-table">
            <thead>
              {entityType === 'movies' && (
                <tr>
                  <th className="w-10"><input type="checkbox" className="rounded bg-surface-800 border-surface-600 text-primary-500" checked={items.length > 0 && selectedIds.length === items.length} onChange={selectAll} /></th>
                  <th>ID</th><th>Title</th><th>Year</th><th>Status</th><th>Tier</th><th>Views</th><th>Actions</th>
                </tr>
              )}
              {entityType === 'tv' && (
                <tr>
                  <th className="w-10"><input type="checkbox" className="rounded bg-surface-800 border-surface-600 text-primary-500" checked={items.length > 0 && selectedIds.length === items.length} onChange={selectAll} /></th>
                  <th>ID</th><th>Title</th><th>Status</th><th>Seasons</th><th>Description</th><th>Actions</th>
                </tr>
              )}
              {entityType === 'actors' && (
                <tr>
                  <th className="w-10"><input type="checkbox" className="rounded bg-surface-800 border-surface-600 text-primary-500" checked={items.length > 0 && selectedIds.length === items.length} onChange={selectAll} /></th>
                  <th>ID</th><th>Name</th><th>Status</th><th>Bio</th><th>Actions</th>
                </tr>
              )}
            </thead>
            <tbody>
              {items.length === 0 && (
                <tr>
                  <td colSpan={8} className="text-center py-16 text-surface-500">
                    <Film size={32} className="mx-auto mb-3 opacity-30" />
                    <p className="mb-1">No content found in catalog.</p>
                    <p className="text-xs text-surface-600">Use <span className="text-primary-400 font-medium">Add Content</span> to add titles via TMDB import or manual entry.</p>
                  </td>
                </tr>
              )}
              {items.map(m => {
                const status = m.status || 'PUBLISHED'
                const statusColor = status === 'DRAFT' ? 'bg-surface-700 text-surface-300' : status === 'PENDING_REVIEW' ? 'bg-amber-500/20 text-amber-400' : status === 'PUBLISHED' ? 'bg-emerald-500/20 text-emerald-400' : 'bg-red-500/20 text-red-400'
                return (
                  <tr key={m.id} className={selectedIds.includes(m.id.toString()) ? 'bg-primary-500/5' : ''}>
                    <td><input type="checkbox" className="rounded bg-surface-800 border-surface-600 text-primary-500" checked={selectedIds.includes(m.id.toString())} onChange={() => toggleSelect(m.id.toString())} /></td>
                    <td className="font-mono text-xs text-surface-500">#{m.id}</td>
                    {entityType === 'movies' && (<>
                      <td className="font-semibold text-surface-100">{m.title}</td>
                      <td>{m.release_year || (m.release_date ? new Date(m.release_date).getFullYear() : '—')}</td>
                      <td><span className={`px-2 py-0.5 rounded text-xs font-medium ${statusColor}`}>{status}</span></td>
                      <td>{m.is_premium ? <span className="badge-amber">Premium</span> : <span className="badge-green">Free</span>}</td>
                      <td className="font-mono text-xs">{m.views?.toLocaleString() ?? 0}</td>
                    </>)}
                    {entityType === 'tv' && (<>
                      <td className="font-semibold text-surface-100">{m.title}</td>
                      <td><span className={`px-2 py-0.5 rounded text-xs font-medium ${statusColor}`}>{status}</span></td>
                      <td>{m.seasons_count} Seasons</td>
                      <td className="text-xs text-surface-400 max-w-xs truncate">{m.overview}</td>
                    </>)}
                    {entityType === 'actors' && (<>
                      <td className="font-semibold text-surface-100">{m.name}</td>
                      <td><span className={`px-2 py-0.5 rounded text-xs font-medium ${statusColor}`}>{status}</span></td>
                      <td className="text-xs text-surface-400 max-w-xs truncate">{m.bio}</td>
                    </>)}
                    <td>
                      <div className="flex items-center gap-1.5">
                        {entityType === 'movies' && (
                          uploadProgress[m.id] !== undefined ? (
                            <div className="w-20 bg-surface-800 rounded-full h-2.5">
                              <div className="bg-primary-500 h-2.5 rounded-full" style={{ width: `${uploadProgress[m.id]}%` }}></div>
                            </div>
                          ) : (
                            <label className="btn-secondary px-2 py-1 text-xs cursor-pointer inline-flex items-center gap-1">
                              <Upload size={12} /> Upload
                              <input type="file" accept="video/mp4,video/x-m4v,video/*" className="hidden"
                                onChange={(e) => { if (e.target.files?.[0]) handleUpload(m.id, e.target.files[0]) }} />
                            </label>
                          )
                        )}
                        <button 
                          onClick={() => navigate(`/content/edit/${m.id}`)}
                          className="btn-ghost px-2 py-1 text-xs inline-flex items-center gap-1"
                          title="Edit in Comprehensive Studio"
                        >
                          <Edit3 size={11} /> Edit
                        </button>
                      </div>
                    </td>
                  </tr>
                )
              })}
            </tbody>
          </table>
        )}
      </div>

      {/* ── Add Content Modal ─────────────────────────────────────────────────── */}
      {showModal && entityType === 'movies' && (
        <MovieUploadWizard 
          onClose={() => setShowModal(false)} 
          onSuccess={() => { setShowModal(false); load() }} 
          availableCategories={availableCategories} 
        />
      )}

      {showModal && entityType !== 'movies' && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4" onClick={e => { if (e.target === e.currentTarget) setShowModal(false) }}>
          {/* Backdrop */}
          <div className="absolute inset-0 bg-black/70 backdrop-blur-sm" />

          <div className="relative z-10 w-full max-w-2xl bg-surface-900 border border-surface-700 rounded-2xl shadow-2xl overflow-hidden animate-fade-in">
            {/* Modal Header */}
            <div className="flex items-center justify-between px-6 py-4 border-b border-surface-800">
              <div>
                <h3 className="text-lg font-bold text-surface-50">Add Content</h3>
                <p className="text-xs text-surface-400 mt-0.5">
                  {modalStep === 'search'
                    ? 'Search TMDB to import metadata, or enter details manually'
                    : 'Review and save content details'}
                </p>
              </div>
              <button onClick={() => setShowModal(false)} className="btn-ghost p-2"><X size={16} /></button>
            </div>

            {/* Step 1: TMDB Search */}
            {modalStep === 'search' && (
              <div className="p-6 space-y-5">
                {/* TMDB Search Bar */}
                <div>
                  <label className="text-xs font-semibold text-surface-400 uppercase tracking-wider mb-2 block">
                    Import Metadata from TMDB
                  </label>
                  <div className="flex gap-2">
                    <div className="relative flex-1">
                      <Search size={14} className="absolute left-3 top-1/2 -translate-y-1/2 text-surface-500" />
                      <input
                        ref={searchInputRef}
                        className="input-field pl-9 w-full"
                        placeholder="Search movie title on TMDB…"
                        value={tmdbQuery}
                        onChange={e => setTmdbQuery(e.target.value)}
                        onKeyDown={e => e.key === 'Enter' && searchTmdb()}
                      />
                    </div>
                    <button
                      onClick={searchTmdb}
                      disabled={tmdbSearching || !tmdbQuery.trim()}
                      className="btn-primary px-4 flex items-center gap-2 disabled:opacity-50"
                      id="tmdb-import-search-btn"
                    >
                      {tmdbSearching ? <Loader2 size={14} className="animate-spin" /> : <Download size={14} />}
                      Import Metadata
                    </button>
                  </div>
                </div>

                {/* TMDB Results */}
                {tmdbSearching && (
                  <div className="flex items-center gap-2 text-surface-400 text-sm py-4">
                    <Loader2 size={16} className="animate-spin" /> Searching TMDB…
                  </div>
                )}

                {tmdbSearchMsg && !tmdbSearching && (
                  <div className="flex items-start gap-2 px-3 py-2.5 rounded-lg bg-amber-500/10 border border-amber-500/20 text-amber-300 text-sm">
                    <AlertCircle size={14} className="mt-0.5 flex-shrink-0" /> {tmdbSearchMsg}
                  </div>
                )}

                {tmdbResults.length > 0 && (
                  <div className="space-y-2 max-h-64 overflow-y-auto pr-1">
                    {tmdbResults.map(result => (
                      <div key={result.tmdb_id}
                        className="flex items-center gap-3 p-3 rounded-xl bg-surface-800/60 border border-surface-700/50 hover:border-primary-500/40 hover:bg-surface-800 transition-all cursor-pointer group"
                        onClick={() => importFromTmdb(result.tmdb_id)}
                      >
                        {result.poster_url ? (
                          <img src={result.poster_url} alt={result.title} className="w-10 h-14 object-cover rounded-md flex-shrink-0" />
                        ) : (
                          <div className="w-10 h-14 rounded-md bg-surface-700 flex items-center justify-center flex-shrink-0">
                            <Film size={16} className="text-surface-500" />
                          </div>
                        )}
                        <div className="flex-1 min-w-0">
                          <p className="font-semibold text-surface-100 text-sm truncate">{result.title}</p>
                          <p className="text-xs text-surface-400">{result.release_date?.slice(0, 4)} · ⭐ {result.vote_average?.toFixed(1)}</p>
                          <p className="text-xs text-surface-500 truncate mt-0.5">{result.overview?.slice(0, 100)}…</p>
                        </div>
                        <div className="flex-shrink-0 flex items-center gap-1 text-xs text-primary-400 group-hover:text-primary-300 transition-colors">
                          {importingId === result.tmdb_id
                            ? <Loader2 size={14} className="animate-spin" />
                            : <><span className="hidden sm:inline">Import</span><ChevronRight size={14} /></>}
                        </div>
                      </div>
                    ))}
                  </div>
                )}

                {/* Divider */}
                <div className="flex items-center gap-3">
                  <div className="flex-1 h-px bg-surface-700" />
                  <span className="text-xs text-surface-500 font-medium">OR</span>
                  <div className="flex-1 h-px bg-surface-700" />
                </div>

                {/* Manual Entry */}
                <button
                  onClick={enterManually}
                  className="w-full btn-secondary py-3 flex items-center justify-center gap-2"
                  id="enter-manually-btn"
                >
                  <Plus size={14} /> Enter Details Manually
                </button>
              </div>
            )}

            {/* Step 2: Content Form */}
            {modalStep === 'form' && (
              <div className="p-6 space-y-4 max-h-[70vh] overflow-y-auto">
                {form.tmdb_id && (
                  <div className="flex items-center gap-2 px-3 py-2 rounded-lg bg-primary-500/10 border border-primary-500/20 text-primary-300 text-xs">
                    <CheckCircle2 size={13} /> Metadata imported from TMDB · You can edit any field before saving.
                  </div>
                )}

                {formError && (
                  <div className="flex items-start gap-2 px-3 py-2.5 rounded-lg bg-red-500/10 border border-red-500/20 text-red-300 text-sm">
                    <AlertCircle size={14} className="mt-0.5 flex-shrink-0" /> {formError}
                  </div>
                )}

                {/* Poster Preview */}
                {form.poster_path && (
                  <div className="flex items-center gap-4">
                    <img src={form.poster_path} alt="Poster" className="w-16 h-24 object-cover rounded-lg border border-surface-700" />
                    <div className="flex-1">
                      <p className="text-xs text-surface-400 mb-1">Poster URL (Supabase Storage or TMDB fallback)</p>
                      <input className="input-field text-xs w-full" value={form.poster_path}
                        onChange={e => setForm(f => ({ ...f, poster_path: e.target.value }))} />
                    </div>
                  </div>
                )}

                {/* Form Fields */}
                <div className="grid grid-cols-2 gap-3">
                  <div className="col-span-2">
                    <label className="form-label">Title *</label>
                    <input id="form-title" className="input-field w-full" placeholder="Movie or show title"
                      value={form.title} onChange={e => setForm(f => ({ ...f, title: e.target.value }))} />
                  </div>

                  <div className="col-span-2">
                    <div className="flex items-center justify-between mb-1">
                      <label className="form-label">Overview / Description</label>
                      <button onClick={aiAssist} disabled={aiGenerating}
                        className="flex items-center gap-1 text-xs text-primary-400 hover:text-primary-300 transition-colors disabled:opacity-50"
                        id="ai-assist-btn">
                        {aiGenerating ? <Loader2 size={11} className="animate-spin" /> : <Sparkles size={11} />}
                        AI Assist
                      </button>
                    </div>
                    <textarea id="form-overview" className="input-field w-full resize-none" rows={4}
                      placeholder="Describe the movie or show…"
                      value={form.overview} onChange={e => setForm(f => ({ ...f, overview: e.target.value }))} />
                  </div>

                  <div>
                    <label className="form-label">Release Date</label>
                    <input className="input-field w-full" type="date"
                      value={form.release_date} onChange={e => setForm(f => ({ ...f, release_date: e.target.value }))} />
                  </div>

                  <div>
                    <label className="form-label">Runtime (minutes)</label>
                    <input className="input-field w-full" type="number" placeholder="120"
                      value={form.runtime} onChange={e => setForm(f => ({ ...f, runtime: e.target.value }))} />
                  </div>

                  <div>
                    <label className="form-label">Rating (0–10)</label>
                    <input className="input-field w-full" type="number" step="0.1" min="0" max="10" placeholder="8.5"
                      value={form.vote_average} onChange={e => setForm(f => ({ ...f, vote_average: e.target.value }))} />
                  </div>

                  <div>
                    <label className="form-label">Language</label>
                    <input className="input-field w-full" placeholder="en"
                      value={form.original_language} onChange={e => setForm(f => ({ ...f, original_language: e.target.value }))} />
                  </div>

                  <div className="col-span-2">
                    <label className="form-label">Genres (comma-separated)</label>
                    <input className="input-field w-full" placeholder="Action, Drama, Sci-Fi"
                      value={form.genres} onChange={e => setForm(f => ({ ...f, genres: e.target.value }))} />
                  </div>

                  <div className="col-span-2">
                    <label className="form-label">Poster URL (leave blank if using Supabase upload)</label>
                    <input className="input-field w-full text-xs" placeholder="https://… or /poster_path from TMDB"
                      value={form.poster_path} onChange={e => setForm(f => ({ ...f, poster_path: e.target.value }))} />
                  </div>

                  <div className="col-span-2">
                    <label className="form-label">Backdrop URL</label>
                    <input className="input-field w-full text-xs" placeholder="https://…"
                      value={form.backdrop_path} onChange={e => setForm(f => ({ ...f, backdrop_path: e.target.value }))} />
                  </div>

                  {/* Advanced Phase 5 Fields */}
                  <div className="col-span-2 border-t border-surface-800 pt-4 mt-2">
                    <div className="flex items-center justify-between mb-3">
                      <h4 className="text-sm font-semibold text-surface-200">Categorization & Discovery</h4>
                      <button onClick={handleAutoTag} disabled={autoTagging}
                        className="flex items-center gap-1 text-xs text-primary-400 hover:text-primary-300 transition-colors bg-primary-500/10 px-3 py-1.5 rounded-lg disabled:opacity-50">
                        {autoTagging ? <Loader2 size={12} className="animate-spin" /> : <Sparkles size={12} />}
                        Auto-Tag Content
                      </button>
                    </div>
                    
                    <div className="grid grid-cols-2 gap-3">
                      <div className="col-span-2">
                        <label className="form-label">Tags (comma-separated)</label>
                        <input className="input-field w-full" placeholder="cyberpunk, dystopia, mind-bending"
                          value={form.tags} onChange={e => setForm(f => ({ ...f, tags: e.target.value }))} />
                      </div>
                      
                      <div className="col-span-2">
                        <label className="form-label">Country / Region of Origin</label>
                        <input className="input-field w-full" placeholder="e.g., USA, South Korea, France"
                          value={form.country} onChange={e => setForm(f => ({ ...f, country: e.target.value }))} />
                      </div>
                      
                      <div>
                        <label className="form-label">Streaming Quality</label>
                        <select className="input-field w-full" value={form.streaming_quality} onChange={e => setForm(f => ({ ...f, streaming_quality: e.target.value }))}>
                          <option value="4K">4K Ultra HD</option>
                          <option value="1080p">1080p Full HD</option>
                          <option value="720p">720p HD</option>
                        </select>
                      </div>
                      
                      <div>
                        <label className="form-label">Watch Status</label>
                        <select className="input-field w-full" value={form.watch_status} onChange={e => setForm(f => ({ ...f, watch_status: e.target.value }))}>
                          <option value="available">Available</option>
                          <option value="coming_soon">Coming Soon</option>
                          <option value="leaving_soon">Leaving Soon</option>
                        </select>
                      </div>
                      
                      <div className="col-span-2">
                        <label className="form-label">Categories (Multi-Select)</label>
                        <div className="grid grid-cols-2 sm:grid-cols-3 gap-2 mt-2 bg-surface-950/50 p-3 rounded-lg border border-surface-800">
                          {availableCategories.map(cat => (
                            <label key={cat.id} className="flex items-center gap-2 text-sm text-surface-300 hover:text-white cursor-pointer">
                              <input 
                                type="checkbox" 
                                className="rounded bg-surface-800 border-surface-600 text-primary-500"
                                checked={form.categories.includes(cat.id.toString())}
                                onChange={(e) => {
                                  const idStr = cat.id.toString();
                                  setForm(f => ({
                                    ...f, 
                                    categories: e.target.checked 
                                      ? [...f.categories, idStr] 
                                      : f.categories.filter(c => c !== idStr)
                                  }))
                                }}
                              />
                              <span className="truncate">{cat.name}</span>
                            </label>
                          ))}
                          {availableCategories.length === 0 && (
                            <div className="col-span-3 text-xs text-surface-500 italic">No categories found. Create some in the Category Engine first.</div>
                          )}
                        </div>
                      </div>
                    </div>
                  </div>

                  <div className="col-span-2 flex items-center gap-3">
                    <input id="form-premium" type="checkbox" className="rounded bg-surface-800 border-surface-600 text-primary-500 w-4 h-4"
                      checked={form.is_premium} onChange={e => setForm(f => ({ ...f, is_premium: e.target.checked }))} />
                    <label htmlFor="form-premium" className="text-sm text-surface-300 cursor-pointer">
                      Premium content (requires active subscription)
                    </label>
                  </div>

                  {form.tmdb_id && (
                    <div className="col-span-2">
                      <label className="form-label">TMDB ID (optional reference)</label>
                      <input className="input-field w-full font-mono text-xs" readOnly value={form.tmdb_id} />
                    </div>
                  )}
                </div>
              </div>
            )}

            {/* Modal Footer */}
            <div className="flex items-center justify-between px-6 py-4 border-t border-surface-800 bg-surface-950/50">
              {modalStep === 'form' ? (
                <>
                  <button onClick={() => setModalStep('search')} className="btn-ghost text-sm">
                    ← Back to Search
                  </button>
                  <button
                    id="save-content-btn"
                    onClick={saveContent}
                    disabled={saving}
                    className="btn-primary flex items-center gap-2 disabled:opacity-50"
                  >
                    {saving ? <Loader2 size={14} className="animate-spin" /> : <CheckCircle2 size={14} />}
                    {saving ? 'Saving…' : 'Save to Catalog'}
                  </button>
                </>
              ) : (
                <>
                  <span className="text-xs text-surface-500">
                    {tmdbAvailable ? 'TMDB available' : <span className="text-amber-400">TMDB unavailable — manual entry only</span>}
                  </span>
                  <button onClick={() => setShowModal(false)} className="btn-ghost text-sm">Cancel</button>
                </>
              )}
            </div>
          </div>
        </div>
      )}
    </div>
  )
}
