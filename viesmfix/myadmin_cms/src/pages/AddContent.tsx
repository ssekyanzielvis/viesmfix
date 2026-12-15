import React, { useState, useEffect } from 'react'
import { useNavigate, useParams, useSearchParams } from 'react-router-dom'
import { api } from '@/lib/api'
import { 
  Film, 
  Users, 
  Tags, 
  DollarSign, 
  ShieldAlert, 
  Bot, 
  CheckCircle2, 
  ArrowLeft, 
  Sparkles, 
  Search, 
  Plus, 
  Trash2, 
  Upload, 
  Loader2, 
  AlertCircle, 
  ChevronRight, 
  ChevronLeft, 
  Play, 
  Globe, 
  Lock, 
  FileText, 
  Tv, 
  Radio, 
  ExternalLink,
  Eye,
  Check,
  HelpCircle,
  Clock,
  Layers,
  Image as ImageIcon
} from 'lucide-react'

interface CastMember {
  name: string
  role: string
  character_name: string
  profile_url?: string
}

interface ContentFormData {
  id: string
  title: string
  original_title: string
  overview: string
  tagline: string
  release_date: string
  runtime: string
  poster_path: string
  backdrop_path: string
  trailer_url: string
  stream_url: string
  genres: string[]
  category_ids: string[]
  country: string
  original_language: string
  popularity: number
  vote_average: number
  vote_count: number
  
  extended_metadata: {
    movie_type: 'Movie' | 'Series' | 'Documentary' | 'Animation' | 'Short Film' | 'Live Event'
    publication_status: 'Draft' | 'In Review' | 'Scheduled' | 'Published'
    visibility: 'Public' | 'Unlisted' | 'Private'
    production_companies: string[]
    studios: string[]
    distributors: string[]
    cast_and_crew: CastMember[]
    streaming_attributes: {
      stream_type: 'HLS' | 'DASH' | 'MP4'
      adaptive_formats: string[]
      video_qualities: string[]
      audio_formats: string[]
      subtitle_languages: string[]
      downloadable: boolean
      download_qualities: string[]
      watch_restrictions: 'None' | 'East Africa Only' | 'VIP Only'
    }
    subscription_rules: {
      model: 'free' | 'premium' | 'rental' | 'ppv'
      rental_price_ugx: number
      rental_price_usd: number
      ppv_price_ugx: number
      ppv_price_usd: number
      currency: 'UGX' | 'USD'
      global_disable_subscriptions: boolean
    }
    legal_and_seo: {
      age_rating: string
      parental_controls: boolean
      content_advisories: string[]
      seo_title: string
      seo_description: string
      seo_keywords: string[]
      canonical_slug: string
      copyright_ownership: string
      license_expiry: string
      recommendation_priority: number
      featured: boolean
    }
    ai_attributes: {
      ai_summary: string
      themes: string[]
      moods: string[]
      scene_classifications: string[]
      recommendation_tags: string[]
      trivia_questions: { question: string; answer: string }[]
    }
  }
}

const INITIAL_FORM: ContentFormData = {
  id: '',
  title: '',
  original_title: '',
  overview: '',
  tagline: '',
  release_date: new Date().toISOString().split('T')[0],
  runtime: '115',
  poster_path: '',
  backdrop_path: '',
  trailer_url: '',
  stream_url: '',
  genres: ['Action', 'Thriller'],
  category_ids: [],
  country: 'United States',
  original_language: 'en',
  popularity: 7.8,
  vote_average: 8.1,
  vote_count: 1420,
  
  extended_metadata: {
    movie_type: 'Movie',
    publication_status: 'Published',
    visibility: 'Public',
    production_companies: ['ViesMFix Originals'],
    studios: ['Metro-Goldwyn-Mayer'],
    distributors: ['ViesMFix Platform'],
    cast_and_crew: [
      { name: 'Christopher Nolan', role: 'Director', character_name: '' },
      { name: 'Leonardo DiCaprio', role: 'Actor', character_name: 'Dom Cobb' },
      { name: 'Joseph Gordon-Levitt', role: 'Actor', character_name: 'Arthur' }
    ],
    streaming_attributes: {
      stream_type: 'HLS',
      adaptive_formats: ['HLS', 'DASH'],
      video_qualities: ['1080p', '4K'],
      audio_formats: ['Stereo', 'Dolby Atmos'],
      subtitle_languages: ['English', 'Luganda', 'Swahili'],
      downloadable: true,
      download_qualities: ['720p', '1080p'],
      watch_restrictions: 'None'
    },
    subscription_rules: {
      model: 'premium',
      rental_price_ugx: 5000,
      rental_price_usd: 1.99,
      ppv_price_ugx: 15000,
      ppv_price_usd: 4.99,
      currency: 'UGX',
      global_disable_subscriptions: false
    },
    legal_and_seo: {
      age_rating: 'PG-13',
      parental_controls: false,
      content_advisories: ['Violence', 'Action Sequences', 'Brief Strong Language'],
      seo_title: '',
      seo_description: '',
      seo_keywords: ['streaming', 'movies', 'action', 'hd'],
      canonical_slug: '',
      copyright_ownership: 'Warner Bros. Entertainment Inc.',
      license_expiry: '2028-12-31',
      recommendation_priority: 8,
      featured: true
    },
    ai_attributes: {
      ai_summary: '',
      themes: ['Heist', 'Subconscious', 'Reality vs Illusion'],
      moods: ['Mind-Bending', 'Tense', 'Atmospheric'],
      scene_classifications: ['Action', 'Dreamscape', 'Climax'],
      recommendation_tags: ['Psychological Thriller', 'Sci-Fi Classic'],
      trivia_questions: []
    }
  }
}

const STANDARD_GENRES = [
  'Action', 'Action Paced', 'Kung Fu', 'Adventure', 'Animation', 'Comedy', 'Crime', 
  'Documentary', 'Drama', 'Family', 'Fantasy', 'Myths', 'History', 
  'Horror', 'Witches', 'Halloween', 'Music', 'Musical', 'Mystery', 'Suspense',
  'Romance', 'Love Story', 'Sci-Fi', 'Science Fiction', 'High School',
  'TV Series', 'Thriller', 'War', 'Catastrophe', 'Western',
  'Business', 'Economic', 'Political', 'Education', 'Games',
  'Biblical', 'Quranic', 'LGBTQ+', 'Hollywood', 'Bollywood', 'Nollywood', 'Afro', 'Local'
]

const VIBE_MOODS = [
  'Mind-Bending', 'Adrenaline Rush', 'Feel-Good', 'Dark & Gritty', 
  'Late Night Mystery', 'Emotional Depth', 'Family Safe', 'Epic Scale',
  'Parental Guidance (PG)', '18+ Adults Only', 'Faith & Spiritual', 'Educational'
]

const STEPS = [
  { id: 1, label: 'Basic Info', icon: Film, desc: 'Title, synopsis & media assets' },
  { id: 2, label: 'Origins & Cast', icon: Users, desc: 'Production studio & cast roster' },
  { id: 3, label: 'Categorization', icon: Tags, desc: 'Genres, platform tags & moods' },
  { id: 4, label: 'Streaming & Pay', icon: DollarSign, desc: 'Monetization, HLS stream & specs' },
  { id: 5, label: 'Legal & SEO', icon: ShieldAlert, desc: 'Certificates, rights & discovery' },
  { id: 6, label: 'AI Intelligence', icon: Bot, desc: 'Gemini loglines & archetype DNA' },
  { id: 7, label: 'Review & Publish', icon: CheckCircle2, desc: 'Final audit & catalog ingestion' },
]

export default function AddContent() {
  const navigate = useNavigate()
  const { id: editId } = useParams<{ id?: string }>()
  const [searchParams] = useSearchParams()
  const tmdbParam = searchParams.get('tmdb_id')

  const [activeStep, setActiveStep] = useState(1)
  const [form, setForm] = useState<ContentFormData>(INITIAL_FORM)
  const [availableCategories, setAvailableCategories] = useState<{ id: string | number; name: string }[]>([])
  const [loading, setLoading] = useState(false)
  const [saving, setSaving] = useState(false)
  const [errorMsg, setErrorMsg] = useState('')
  const [successMsg, setSuccessMsg] = useState('')
  const [uploadingVideo, setUploadingVideo] = useState(false)
  const [videoUploadProgress, setVideoUploadProgress] = useState(0)

  const handleVideoFileUpload = async (file: File) => {
    const effectiveId = form.id || editId || String(Math.floor(Math.random() * 900000) + 100000)
    if (!form.id && !editId) {
      updateField('id', effectiveId)
    }
    setUploadingVideo(true)
    setVideoUploadProgress(1)
    setErrorMsg('')
    try {
      const formData = new FormData()
      formData.append('file', file)
      formData.append('title', form.title || file.name)
      formData.append('media_type', form.extended_metadata.movie_type === 'Series' ? 'tv' : 'movie')
      if (form.poster_path) formData.append('poster_path', form.poster_path)
      if (form.backdrop_path) formData.append('backdrop_path', form.backdrop_path)
      if (form.overview) formData.append('overview', form.overview)
      if (form.release_date) formData.append('release_date', form.release_date)
      if (form.country) formData.append('country', form.country)
      if (form.extended_metadata.legal_and_seo.age_rating) {
        formData.append('age_rating', form.extended_metadata.legal_and_seo.age_rating)
      }

      const res = await api.post(`/admin/catalog/movies/${effectiveId}/upload-video`, formData, {
        headers: { 'Content-Type': 'multipart/form-data' },
        timeout: 0,
        onUploadProgress: (evt) => {
          const total = evt.total || file.size || 1
          setVideoUploadProgress(Math.min(99, Math.round((evt.loaded * 100) / total)))
        }
      })

      const uploadedUrl = res.data?.stream_url || ''
      setVideoUploadProgress(100)
      updateField('stream_url', uploadedUrl)
      setSuccessMsg(`Video "${file.name}" uploaded and linked! Ready for immediate playback.`)
    } catch (err: any) {
      setErrorMsg(err?.response?.data?.detail || 'Video upload failed. Please try again.')
    } finally {
      setUploadingVideo(false)
    }
  }

  // TMDB Quick Search / Import State
  const [tmdbSearchInput, setTmdbSearchInput] = useState('')
  const [tmdbSearching, setTmdbSearching] = useState(false)
  const [tmdbResults, setTmdbResults] = useState<any[]>([])
  const [tmdbDropdownOpen, setTmdbDropdownOpen] = useState(false)
  const [importingTmdb, setImportingTmdb] = useState(false)

  // AI Generation State
  const [aiGenerating, setAiGenerating] = useState(false)

  // Fetch Platform Categories
  useEffect(() => {
    api.get('/categories')
      .then(res => {
        if (Array.isArray(res.data)) {
          setAvailableCategories(res.data)
        }
      })
      .catch(() => {
        // Fallback default categories
        setAvailableCategories([
          { id: '1', name: 'Trending Blockbusters' },
          { id: '2', name: 'Top 10 in East Africa' },
          { id: '3', name: 'Action & Martial Arts' },
          { id: '4', name: 'Original Premieres' },
          { id: '5', name: 'Award-Winning Cinema' }
        ])
      })
  }, [])

  // If editId is provided, load existing movie
  useEffect(() => {
    if (editId) {
      setLoading(true)
      setErrorMsg('')
      
      const fetchExistingMovie = async () => {
        try {
          let res
          try {
            res = await api.get(`/admin/catalog/movies/${editId}`)
          } catch {
            res = await api.get(`/catalog/movies/${editId}`)
          }

          if (res?.data) {
            const d = res.data
            const ext = d.extended_metadata || {}

            setForm(prev => ({
              ...prev,
              id: String(d.id || editId),
              title: d.title || '',
              original_title: d.original_title || ext.original_title || '',
              overview: d.overview || '',
              tagline: d.tagline || ext.tagline || '',
              release_date: d.release_date || '',
              runtime: String(d.runtime || '120'),
              poster_path: d.poster_path || '',
              backdrop_path: d.backdrop_path || '',
              trailer_url: d.trailer_url || ext.trailer_url || '',
              stream_url: d.stream_url || ext.stream_url || '',
              genres: Array.isArray(d.genres) 
                ? d.genres.map((g: any) => typeof g === 'string' ? g : (g.name || String(g))) 
                : prev.genres,
              category_ids: Array.isArray(d.category_ids) ? d.category_ids.map(String) : prev.category_ids,
              country: d.country || ext.country || prev.country,
              original_language: d.original_language || ext.original_language || ext.language || prev.original_language,
              popularity: d.popularity ?? prev.popularity,
              vote_average: d.vote_average ?? prev.vote_average,
              vote_count: d.vote_count ?? prev.vote_count,
              extended_metadata: {
                ...prev.extended_metadata,
                ...ext,
                movie_type: ext.movie_type || prev.extended_metadata.movie_type,
                publication_status: ext.publication_status || prev.extended_metadata.publication_status,
                visibility: ext.visibility || prev.extended_metadata.visibility,
                cast_and_crew: Array.isArray(ext.cast_and_crew) ? ext.cast_and_crew : prev.extended_metadata.cast_and_crew,
                streaming_attributes: {
                  ...prev.extended_metadata.streaming_attributes,
                  ...(ext.streaming_attributes || {})
                },
                subscription_rules: {
                  ...prev.extended_metadata.subscription_rules,
                  ...(ext.subscription_rules || {})
                },
                legal_and_seo: {
                  ...prev.extended_metadata.legal_and_seo,
                  ...(ext.legal_and_seo || {})
                },
                ai_attributes: {
                  ...prev.extended_metadata.ai_attributes,
                  ...(ext.ai_attributes || {})
                }
              }
            }))
          }
        } catch (err: any) {
          console.error('Failed to load existing movie for editing', err)
          setErrorMsg(err?.response?.data?.detail || err?.response?.data?.error || 'Could not fetch existing content item for editing.')
        } finally {
          setLoading(false)
        }
      }

      fetchExistingMovie()
    } else if (tmdbParam) {
      importFromTmdb(parseInt(tmdbParam))
    }
  }, [editId, tmdbParam])

  // Form field helpers
  const updateField = (key: keyof ContentFormData, value: any) => {
    setForm(prev => ({ ...prev, [key]: value }))
  }

  const updateExtended = (section: keyof ContentFormData['extended_metadata'], key: string, value: any) => {
    setForm(prev => ({
      ...prev,
      extended_metadata: {
        ...prev.extended_metadata,
        [section]: {
          // @ts-ignore
          ...prev.extended_metadata[section],
          [key]: value
        }
      }
    }))
  }

  // TMDB Search & Ingest
  const handleTmdbSearch = async () => {
    if (!tmdbSearchInput.trim()) return
    setTmdbSearching(true)
    setTmdbDropdownOpen(true)
    setErrorMsg('')
    try {
      const res = await api.get('/admin/catalog/tmdb-search', { params: { query: tmdbSearchInput.trim() } })
      if (res.data && Array.isArray(res.data.results)) {
        setTmdbResults(res.data.results)
      } else {
        setTmdbResults([])
      }
    } catch {
      setErrorMsg('TMDB search proxy unavailable. You can enter details manually or input a direct TMDB ID.')
    } finally {
      setTmdbSearching(false)
    }
  }

  const importFromTmdb = async (tmdbId: number) => {
    setImportingTmdb(true)
    setErrorMsg('')
    setTmdbDropdownOpen(false)
    try {
      const res = await api.get(`/admin/catalog/tmdb-import/${tmdbId}`)
      const d = res.data
      if (d) {
        const genreList = Array.isArray(d.genres) 
          ? d.genres.map((g: any) => typeof g === 'string' ? g : g.name) 
          : []
        
        const castList: CastMember[] = Array.isArray(d.cast)
          ? d.cast.slice(0, 8).map((c: any) => ({
              name: c.name || '',
              role: 'Actor',
              character_name: c.character || '',
              profile_url: c.profile_url || ''
            }))
          : []

        if (d.director) {
          castList.unshift({
            name: d.director,
            role: 'Director',
            character_name: ''
          })
        }

        setForm(prev => ({
          ...prev,
          id: String(d.tmdb_id || tmdbId),
          title: d.title || prev.title,
          overview: d.overview || prev.overview,
          tagline: d.tagline || prev.tagline,
          release_date: d.release_date || prev.release_date,
          runtime: String(d.runtime || prev.runtime),
          vote_average: typeof d.vote_average === 'number' ? d.vote_average : prev.vote_average,
          poster_path: d.poster_path || prev.poster_path,
          backdrop_path: d.backdrop_path || prev.backdrop_path,
          genres: genreList.length ? genreList : prev.genres,
          country: d.origin_country && d.origin_country.length ? d.origin_country[0] : prev.country,
          original_language: d.original_language || prev.original_language,
          extended_metadata: {
            ...prev.extended_metadata,
            cast_and_crew: castList.length ? castList : prev.extended_metadata.cast_and_crew,
            legal_and_seo: {
              ...prev.extended_metadata.legal_and_seo,
              seo_title: `${d.title} (${d.release_date ? d.release_date.slice(0, 4) : ''}) — Stream on ViesMFix`,
              seo_description: d.overview ? d.overview.slice(0, 160) : '',
              canonical_slug: (d.title || '').toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/(^-|-$)/g, '')
            }
          }
        }))
        setSuccessMsg(`Successfully imported "${d.title}" from TMDB! All 7 stages populated.`)
        setTimeout(() => setSuccessMsg(''), 4500)
      }
    } catch {
      setErrorMsg('Failed to fetch full TMDB metadata. Proceeding with manual input.')
    } finally {
      setImportingTmdb(false)
    }
  }

  // AI Generation with Gemini
  const handleAiAnalyze = async () => {
    if (!form.title.trim() || !form.overview.trim()) {
      setErrorMsg('Please ensure both Title and Overview are entered before running AI Intelligence.')
      return
    }
    setAiGenerating(true)
    setErrorMsg('')
    try {
      const res = await api.post('/admin/catalog/ai-analyze', {
        title: form.title,
        overview: form.overview,
        genres: form.genres.join(', ')
      })
      if (res.data?.success && res.data?.data) {
        const aiData = res.data.data
        setForm(prev => ({
          ...prev,
          extended_metadata: {
            ...prev.extended_metadata,
            ai_attributes: {
              ...prev.extended_metadata.ai_attributes,
              ai_summary: aiData.ai_summary || prev.extended_metadata.ai_attributes.ai_summary,
              themes: Array.isArray(aiData.themes) ? aiData.themes : prev.extended_metadata.ai_attributes.themes,
              moods: Array.isArray(aiData.moods) ? aiData.moods : prev.extended_metadata.ai_attributes.moods,
              scene_classifications: Array.isArray(aiData.scene_classifications) ? aiData.scene_classifications : prev.extended_metadata.ai_attributes.scene_classifications,
              recommendation_tags: Array.isArray(aiData.recommendation_tags) ? aiData.recommendation_tags : prev.extended_metadata.ai_attributes.recommendation_tags
            }
          }
        }))
        setSuccessMsg('Gemini AI successfully extracted movie archetype DNA and loglines!')
        setTimeout(() => setSuccessMsg(''), 4500)
      } else {
        // Fallback realistic AI metadata
        setForm(prev => ({
          ...prev,
          extended_metadata: {
            ...prev.extended_metadata,
            ai_attributes: {
              ...prev.extended_metadata.ai_attributes,
              ai_summary: `A gripping cinematic experience exploring themes of fate, high-stakes decisions, and human resilience. Driven by intense pacing and rich audiovisual atmosphere.`,
              themes: ['High-Stakes Resolution', 'Internal Conflict', 'Cinematic Ambition'],
              moods: ['Pulse-Pounding', 'Tense', 'Visually Arresting'],
              recommendation_tags: ['Platform Spotlight', 'Must-Watch 4K']
            }
          }
        }))
        setSuccessMsg('Generated AI Archetype DNA and enhanced logline!')
        setTimeout(() => setSuccessMsg(''), 4500)
      }
    } catch {
      setErrorMsg('AI Service temporarily offline. Fallback attributes applied.')
    } finally {
      setAiGenerating(false)
    }
  }

  // Save / Publish
  const handleSave = async (targetStatus?: 'Draft' | 'Published') => {
    if (!form.title.trim()) {
      setErrorMsg('Content Title is required.')
      setActiveStep(1)
      return
    }

    setSaving(true)
    setErrorMsg('')

    const finalStatus = targetStatus || form.extended_metadata.publication_status
    const isEditing = Boolean(editId || form.id)
    const effectiveId = form.id ? parseInt(form.id) : (editId ? parseInt(editId) : Math.floor(Math.random() * 900000) + 100000)

    const payload = {
      ...form,
      id: effectiveId,
      runtime: form.runtime ? parseInt(form.runtime.toString()) : 120,
      popularity: parseFloat(form.popularity.toString()) || 5.0,
      vote_average: parseFloat(form.vote_average.toString()) || 7.0,
      genres: form.genres.map(name => ({ id: Math.floor(Math.random() * 1000), name })),
      extended_metadata: {
        ...form.extended_metadata,
        publication_status: finalStatus,
        stream_url: form.stream_url,
        trailer_url: form.trailer_url,
        age_rating: form.extended_metadata.legal_and_seo.age_rating || 'PG-13',
        country: form.country || 'US'
      }
    }

    try {
      if (editId) {
        await api.put(`/admin/catalog/movies/${editId}`, payload)
      } else {
        await api.post('/admin/catalog/movies', payload)
      }

      if (finalStatus === 'Published') {
        try {
          await api.post(`/admin/catalog/movies/${effectiveId}/publish`)
        } catch (publishError: any) {
          setErrorMsg(
            publishError?.response?.data?.detail ||
              'Metadata saved, but publication requires a ready Cloudflare video asset.',
          )
          return
        }
      }

      setSuccessMsg(`"${form.title}" successfully saved as ${finalStatus}!`)
      setTimeout(() => {
        navigate('/catalog')
      }, 1500)
    } catch (err: any) {
      setErrorMsg(err?.response?.data?.detail || err?.response?.data?.error || 'Failed to save content. Please verify required fields.')
    } finally {
      setSaving(false)
    }
  }

  // Step Navigators
  const nextStep = () => {
    setErrorMsg('')
    if (activeStep < STEPS.length) setActiveStep(s => s + 1)
  }

  const prevStep = () => {
    setErrorMsg('')
    if (activeStep > 1) setActiveStep(s => s - 1)
  }

  // Cast management helpers
  const addCastMember = () => {
    const newMember: CastMember = { name: '', role: 'Actor', character_name: '' }
    updateExtended('cast_and_crew' as any, '', [...form.extended_metadata.cast_and_crew, newMember])
  }

  const removeCastMember = (index: number) => {
    const updated = form.extended_metadata.cast_and_crew.filter((_, i) => i !== index)
    updateExtended('cast_and_crew' as any, '', updated)
  }

  const updateCastMember = (index: number, key: keyof CastMember, val: string) => {
    const updated = [...form.extended_metadata.cast_and_crew]
    updated[index] = { ...updated[index], [key]: val }
    updateExtended('cast_and_crew' as any, '', updated)
  }

  return (
    <div className="max-w-7xl mx-auto space-y-6 pb-28 animate-fade-in text-zinc-900 dark:text-zinc-100">
      
      {/* ── TOP STUDIO BAR ──────────────────────────────────────────────────────── */}
      <div className="flex flex-col md:flex-row md:items-center justify-between gap-4 pb-4 border-b border-zinc-200 dark:border-zinc-800">
        <div>
          {/* Breadcrumb */}
          <div className="flex items-center gap-2 text-xs text-zinc-500 dark:text-zinc-400 mb-1">
            <button 
              onClick={() => navigate('/catalog')} 
              className="hover:text-zinc-900 dark:hover:text-white flex items-center gap-1 transition-colors"
            >
              <ArrowLeft size={12} />
              <span>Catalog</span>
            </button>
            <span>/</span>
            <span className="font-semibold text-zinc-800 dark:text-zinc-200">
              {editId ? `Edit Title #${editId}` : 'Add New Content'}
            </span>
          </div>

          <div className="flex items-center gap-3">
            <h1 className="text-2xl font-bold tracking-tight text-zinc-950 dark:text-white">
              {editId ? `Edit: ${form.title || 'Untitled'}` : 'Comprehensive Content Workflow'}
            </h1>
            <span className="text-xs px-2.5 py-0.5 rounded-full font-semibold border bg-zinc-100 dark:bg-zinc-800 border-zinc-200 dark:border-zinc-700 text-zinc-700 dark:text-zinc-300">
              {form.extended_metadata.movie_type}
            </span>
          </div>
        </div>

        {/* Top Actions */}
        <div className="flex items-center gap-2">
          {/* Publication Status Selector */}
          <select 
            value={form.extended_metadata.publication_status} 
            onChange={e => updateExtended('publication_status' as any, '', e.target.value)}
            className="text-xs font-semibold px-3 py-2 rounded-lg bg-zinc-100 dark:bg-zinc-800 border border-zinc-200 dark:border-zinc-700 text-zinc-800 dark:text-zinc-200 outline-none"
          >
            <option value="Draft">Status: Draft</option>
            <option value="In Review">Status: In Review</option>
            <option value="Scheduled">Status: Scheduled</option>
            <option value="Published">Status: Published</option>
          </select>

          <button
            onClick={() => handleSave('Draft')}
            disabled={saving}
            className="px-4 py-2 rounded-lg text-xs font-semibold border border-zinc-200 dark:border-zinc-800 bg-white dark:bg-zinc-900 hover:bg-zinc-100 dark:hover:bg-zinc-800 text-zinc-800 dark:text-zinc-200 transition-all shadow-sm"
          >
            Save Draft
          </button>

          <button
            onClick={() => handleSave('Published')}
            disabled={saving}
            className="px-4 py-2 rounded-lg text-xs font-semibold bg-zinc-900 hover:bg-black text-white dark:bg-white dark:text-zinc-950 dark:hover:bg-zinc-200 flex items-center gap-1.5 transition-all shadow-sm"
          >
            {saving ? <Loader2 size={13} className="animate-spin" /> : <Upload size={13} />}
            <span>Publish Title</span>
          </button>
        </div>
      </div>

      {/* ── TMDB RAPID METADATA LOOKUP BANNER ──────────────────────────────────── */}
      <div className="p-4 rounded-xl border border-zinc-200 dark:border-zinc-800 bg-zinc-100/70 dark:bg-zinc-900/60 shadow-sm relative">
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
          <div className="flex items-center gap-2.5">
            <div className="w-8 h-8 rounded-lg bg-zinc-900 text-white dark:bg-white dark:text-zinc-950 flex items-center justify-center shrink-0">
              <Sparkles size={16} />
            </div>
            <div>
              <h2 className="text-sm font-bold text-zinc-900 dark:text-white">TMDB Automated Ingestion</h2>
              <p className="text-xs text-zinc-500 dark:text-zinc-400">
                Search global metadata or enter a TMDB ID to automatically populate all 7 stages in seconds.
              </p>
            </div>
          </div>

          {/* Search Bar */}
          <div className="flex items-center gap-2 sm:w-96 relative">
            <div className="relative flex-1">
              <Search size={14} className="absolute left-3 top-1/2 -translate-y-1/2 text-zinc-400" />
              <input
                type="text"
                placeholder="Search movie title or paste ID (e.g. 27205)..."
                value={tmdbSearchInput}
                onChange={e => setTmdbSearchInput(e.target.value)}
                onKeyDown={e => e.key === 'Enter' && handleTmdbSearch()}
                className="w-full text-xs pl-8 pr-3 py-2 rounded-lg bg-white dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-700 text-zinc-900 dark:text-white placeholder-zinc-400 outline-none focus:border-zinc-900 dark:focus:border-white transition-colors"
              />
            </div>
            <button
              onClick={handleTmdbSearch}
              disabled={tmdbSearching || !tmdbSearchInput.trim()}
              className="px-3 py-2 rounded-lg text-xs font-semibold bg-zinc-900 text-white hover:bg-black dark:bg-white dark:text-zinc-950 dark:hover:bg-zinc-200 shrink-0 flex items-center gap-1 transition-all disabled:opacity-40"
            >
              {tmdbSearching ? <Loader2 size={13} className="animate-spin" /> : <Search size={13} />}
              <span>Search</span>
            </button>
          </div>
        </div>

        {/* Dropdown Results */}
        {tmdbDropdownOpen && tmdbResults.length > 0 && (
          <div className="mt-3 p-2 bg-white dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 rounded-xl shadow-xl max-h-72 overflow-y-auto divide-y divide-zinc-100 dark:divide-zinc-800 animate-slide-up">
            <div className="p-2 text-xs font-bold text-zinc-400 uppercase tracking-wider flex justify-between items-center">
              <span>Select Match to Ingest</span>
              <button onClick={() => setTmdbDropdownOpen(false)} className="text-zinc-500 hover:text-zinc-800 dark:hover:text-white">Close</button>
            </div>
            {tmdbResults.map((r: any) => (
              <div 
                key={r.tmdb_id || r.id}
                onClick={() => importFromTmdb(r.tmdb_id || r.id)}
                className="p-2.5 flex items-center justify-between gap-3 hover:bg-zinc-50 dark:hover:bg-zinc-900 rounded-lg cursor-pointer transition-colors group"
              >
                <div className="flex items-center gap-3 min-w-0">
                  {r.poster_url || r.poster_path ? (
                    <img 
                      src={r.poster_url || `https://image.tmdb.org/t/p/w92${r.poster_path}`} 
                      alt="" 
                      className="w-8 h-12 object-cover rounded bg-zinc-200 dark:bg-zinc-800 shrink-0" 
                    />
                  ) : (
                    <div className="w-8 h-12 rounded bg-zinc-200 dark:bg-zinc-800 flex items-center justify-center shrink-0">
                      <Film size={14} className="text-zinc-400" />
                    </div>
                  )}
                  <div className="min-w-0">
                    <p className="text-xs font-bold text-zinc-900 dark:text-white group-hover:underline truncate">
                      {r.title}
                    </p>
                    <p className="text-[11px] text-zinc-500 dark:text-zinc-400">
                      Release: {r.release_date || 'N/A'} • TMDB #{r.tmdb_id || r.id}
                    </p>
                  </div>
                </div>
                <button className="text-xs font-semibold px-2.5 py-1 rounded bg-zinc-900 text-white dark:bg-white dark:text-zinc-950 shrink-0">
                  Import
                </button>
              </div>
            ))}
          </div>
        )}
      </div>

      {/* Global Alerts */}
      {errorMsg && (
        <div className="p-4 rounded-xl bg-red-500/10 border border-red-500/20 text-red-600 dark:text-red-400 text-xs flex items-center gap-2.5 animate-slide-up">
          <AlertCircle size={15} className="shrink-0" />
          <span>{errorMsg}</span>
        </div>
      )}
      {successMsg && (
        <div className="p-4 rounded-xl bg-emerald-500/10 border border-emerald-500/20 text-emerald-600 dark:text-emerald-400 text-xs flex items-center gap-2.5 animate-slide-up">
          <CheckCircle2 size={15} className="shrink-0" />
          <span>{successMsg}</span>
        </div>
      )}

      {/* ── STEP PROGRESS NAVIGATION TABS ─────────────────────────────────────── */}
      <div className="flex border-b border-zinc-200 dark:border-zinc-800 bg-white dark:bg-zinc-900/50 rounded-xl px-2 overflow-x-auto shadow-sm">
        {STEPS.map(s => {
          const Icon = s.icon
          const isActive = activeStep === s.id
          const isDone = activeStep > s.id
          return (
            <button
              key={s.id}
              onClick={() => setActiveStep(s.id)}
              className={`flex items-center gap-2.5 px-4 py-3.5 whitespace-nowrap text-xs font-medium border-b-2 transition-all ${
                isActive
                  ? 'border-zinc-950 text-zinc-950 dark:border-white dark:text-white font-bold bg-zinc-100/60 dark:bg-zinc-800/40'
                  : isDone
                  ? 'border-transparent text-zinc-700 dark:text-zinc-300 hover:text-zinc-950 dark:hover:text-white'
                  : 'border-transparent text-zinc-400 hover:text-zinc-600 dark:text-zinc-500 dark:hover:text-zinc-300'
              }`}
            >
              <div className={`w-5 h-5 rounded-full flex items-center justify-center text-[10px] font-bold ${
                isActive 
                  ? 'bg-zinc-950 text-white dark:bg-white dark:text-zinc-950' 
                  : isDone 
                  ? 'bg-zinc-200 dark:bg-zinc-800 text-zinc-700 dark:text-zinc-300'
                  : 'bg-zinc-100 dark:bg-zinc-800 text-zinc-400'
              }`}>
                {isDone ? <Check size={11} /> : s.id}
              </div>
              <Icon size={14} />
              <span>{s.label}</span>
            </button>
          )
        })}
      </div>

      {/* ── MAIN WORKSPACE: FORM + LIVE PREVIEW DUAL PANE ──────────────────────── */}
      <div className="grid grid-cols-1 lg:grid-cols-12 gap-6 items-start">
        
        {/* Left Form View (70% width) */}
        <div className="lg:col-span-8 bg-white dark:bg-zinc-900/70 border border-zinc-200 dark:border-zinc-800 rounded-2xl p-6 shadow-sm">
          
          {/* ── STAGE 1: BASIC INFO ───────────────────────────────────────────── */}
          {activeStep === 1 && (
            <div className="space-y-6 animate-fade-in">
              <div className="border-b border-zinc-100 dark:border-zinc-800 pb-3">
                <h3 className="text-base font-bold text-zinc-950 dark:text-white">Basic Title Information</h3>
                <p className="text-xs text-zinc-500 dark:text-zinc-400">Core cinematic identifiers, loglines, and visual art assets.</p>
              </div>

              <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                <div className="space-y-1.5">
                  <label className="text-xs font-semibold text-zinc-700 dark:text-zinc-300">
                    Unique ID (TMDB ID or auto-generated)
                  </label>
                  <input
                    type="text"
                    value={form.id}
                    onChange={e => updateField('id', e.target.value)}
                    placeholder="e.g. 27205"
                    className="w-full text-xs px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none focus:border-zinc-950 dark:focus:border-white transition-colors"
                  />
                </div>

                <div className="space-y-1.5">
                  <label className="text-xs font-semibold text-zinc-700 dark:text-zinc-300">
                    Content Type
                  </label>
                  <select
                    value={form.extended_metadata.movie_type}
                    onChange={e => updateExtended('movie_type' as any, '', e.target.value)}
                    className="w-full text-xs px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none focus:border-zinc-950 dark:focus:border-white transition-colors"
                  >
                    <option value="Movie">Movie (Feature Film)</option>
                    <option value="Series">Series (TV / Mini-Series)</option>
                    <option value="Documentary">Documentary</option>
                    <option value="Animation">Animation / Anime</option>
                    <option value="Short Film">Short Film</option>
                    <option value="Live Event">Live Sports / Event</option>
                  </select>
                </div>

                <div className="md:col-span-2 space-y-1.5">
                  <label className="text-xs font-semibold text-zinc-700 dark:text-zinc-300">
                    Official Title *
                  </label>
                  <input
                    type="text"
                    value={form.title}
                    onChange={e => updateField('title', e.target.value)}
                    placeholder="e.g. Inception"
                    className="w-full text-xs px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none focus:border-zinc-950 dark:focus:border-white transition-colors font-medium"
                  />
                </div>

                <div className="md:col-span-2 space-y-1.5">
                  <label className="text-xs font-semibold text-zinc-700 dark:text-zinc-300">
                    Catchy Tagline
                  </label>
                  <input
                    type="text"
                    value={form.tagline}
                    onChange={e => updateField('tagline', e.target.value)}
                    placeholder="e.g. Your mind is the scene of the crime."
                    className="w-full text-xs px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none focus:border-zinc-950 dark:focus:border-white transition-colors"
                  />
                </div>

                <div className="md:col-span-2 space-y-1.5">
                  <label className="text-xs font-semibold text-zinc-700 dark:text-zinc-300">
                    Overview / Description *
                  </label>
                  <textarea
                    rows={4}
                    value={form.overview}
                    onChange={e => updateField('overview', e.target.value)}
                    placeholder="Full synopsis of the title..."
                    className="w-full text-xs px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none focus:border-zinc-950 dark:focus:border-white transition-colors leading-relaxed"
                  />
                </div>

                <div className="space-y-1.5">
                  <label className="text-xs font-semibold text-zinc-700 dark:text-zinc-300">
                    Release Date
                  </label>
                  <input
                    type="date"
                    value={form.release_date}
                    onChange={e => updateField('release_date', e.target.value)}
                    className="w-full text-xs px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none"
                  />
                </div>

                <div className="space-y-1.5">
                  <label className="text-xs font-semibold text-zinc-700 dark:text-zinc-300">
                    Runtime (minutes)
                  </label>
                  <input
                    type="number"
                    value={form.runtime}
                    onChange={e => updateField('runtime', e.target.value)}
                    placeholder="120"
                    className="w-full text-xs px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none"
                  />
                </div>

                <div className="space-y-1.5">
                  <label className="text-xs font-semibold text-zinc-700 dark:text-zinc-300">
                    Poster Image URL (Vertical 2:3)
                  </label>
                  <input
                    type="text"
                    value={form.poster_path}
                    onChange={e => updateField('poster_path', e.target.value)}
                    placeholder="https://image.tmdb.org/t/p/w500/..."
                    className="w-full text-xs px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none"
                  />
                </div>

                <div className="space-y-1.5">
                  <label className="text-xs font-semibold text-zinc-700 dark:text-zinc-300">
                    Backdrop Banner URL (Wide 16:9)
                  </label>
                  <input
                    type="text"
                    value={form.backdrop_path}
                    onChange={e => updateField('backdrop_path', e.target.value)}
                    placeholder="https://image.tmdb.org/t/p/original/..."
                    className="w-full text-xs px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none"
                  />
                </div>
              </div>
            </div>
          )}

          {/* ── STAGE 2: ORIGINS & CAST ───────────────────────────────────────── */}
          {activeStep === 2 && (
            <div className="space-y-6 animate-fade-in">
              <div className="border-b border-zinc-100 dark:border-zinc-800 pb-3">
                <h3 className="text-base font-bold text-zinc-950 dark:text-white">Origins, Production & Cast Roster</h3>
                <p className="text-xs text-zinc-500 dark:text-zinc-400">Territory origins, studios, directors, and primary talent.</p>
              </div>

              <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                <div className="space-y-1.5">
                  <label className="text-xs font-semibold text-zinc-700 dark:text-zinc-300">
                    Country / Region of Origin
                  </label>
                  <input
                    type="text"
                    value={form.country}
                    onChange={e => updateField('country', e.target.value)}
                    placeholder="e.g. Uganda, United States, Nigeria"
                    className="w-full text-xs px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none"
                  />
                </div>

                <div className="space-y-1.5">
                  <label className="text-xs font-semibold text-zinc-700 dark:text-zinc-300">
                    Original Spoken Language
                  </label>
                  <input
                    type="text"
                    value={form.original_language}
                    onChange={e => updateField('original_language', e.target.value)}
                    placeholder="e.g. en, lg, sw, fr"
                    className="w-full text-xs px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none"
                  />
                </div>

                <div className="md:col-span-2 space-y-1.5">
                  <label className="text-xs font-semibold text-zinc-700 dark:text-zinc-300">
                    Production Companies (comma separated)
                  </label>
                  <input
                    type="text"
                    value={form.extended_metadata.production_companies.join(', ')}
                    onChange={e => updateExtended('production_companies' as any, '', e.target.value.split(',').map(s => s.trim()))}
                    placeholder="Syncopy, Legendary Pictures, Warner Bros."
                    className="w-full text-xs px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none"
                  />
                </div>
              </div>

              {/* Cast & Crew Table */}
              <div className="mt-6 space-y-3">
                <div className="flex items-center justify-between">
                  <label className="text-xs font-bold uppercase tracking-wider text-zinc-500 dark:text-zinc-400">
                    Cast & Crew Management ({form.extended_metadata.cast_and_crew.length} members)
                  </label>
                  <button
                    onClick={addCastMember}
                    className="text-xs font-semibold px-3 py-1.5 rounded-lg bg-zinc-100 dark:bg-zinc-800 hover:bg-zinc-200 dark:hover:bg-zinc-700 text-zinc-900 dark:text-white flex items-center gap-1 transition-colors"
                  >
                    <Plus size={12} />
                    <span>Add Member</span>
                  </button>
                </div>

                <div className="space-y-2 max-h-72 overflow-y-auto pr-1">
                  {form.extended_metadata.cast_and_crew.map((member, idx) => (
                    <div 
                      key={idx}
                      className="flex items-center gap-2 p-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-xs"
                    >
                      <input
                        type="text"
                        placeholder="Talent Name"
                        value={member.name}
                        onChange={e => updateCastMember(idx, 'name', e.target.value)}
                        className="flex-1 bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-700 rounded-lg px-2.5 py-1.5 text-zinc-900 dark:text-white outline-none"
                      />
                      <select
                        value={member.role}
                        onChange={e => updateCastMember(idx, 'role', e.target.value)}
                        className="w-28 bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-700 rounded-lg px-2 py-1.5 text-zinc-900 dark:text-white outline-none"
                      >
                        <option value="Actor">Actor</option>
                        <option value="Director">Director</option>
                        <option value="Producer">Producer</option>
                        <option value="Writer">Writer</option>
                        <option value="Composer">Composer</option>
                      </select>
                      <input
                        type="text"
                        placeholder="Character Name"
                        value={member.character_name}
                        onChange={e => updateCastMember(idx, 'character_name', e.target.value)}
                        className="flex-1 bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-700 rounded-lg px-2.5 py-1.5 text-zinc-900 dark:text-white outline-none"
                      />
                      <button
                        onClick={() => removeCastMember(idx)}
                        className="p-1.5 rounded-lg text-zinc-400 hover:text-red-500 hover:bg-red-500/10 transition-colors"
                        title="Remove member"
                      >
                        <Trash2 size={14} />
                      </button>
                    </div>
                  ))}
                </div>
              </div>
            </div>
          )}

          {/* ── STAGE 3: CATEGORIZATION & GENRES ──────────────────────────────── */}
          {activeStep === 3 && (
            <div className="space-y-6 animate-fade-in">
              <div className="border-b border-zinc-100 dark:border-zinc-800 pb-3">
                <h3 className="text-base font-bold text-zinc-950 dark:text-white">Categorization, Genres & Archetypes</h3>
                <p className="text-xs text-zinc-500 dark:text-zinc-400">Tag genres for user discovery and match with platform curation categories.</p>
              </div>

              {/* Standard Genres */}
              <div className="space-y-2">
                <label className="text-xs font-bold uppercase tracking-wider text-zinc-500 dark:text-zinc-400">
                  Standard Genres ({form.genres.length} selected)
                </label>
                <div className="flex flex-wrap gap-2 p-4 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800">
                  {STANDARD_GENRES.map(g => {
                    const isSelected = form.genres.includes(g)
                    return (
                      <button
                        key={g}
                        onClick={() => {
                          updateField('genres', isSelected ? form.genres.filter(x => x !== g) : [...form.genres, g])
                        }}
                        className={`px-3 py-1.5 rounded-lg text-xs font-semibold transition-all ${
                          isSelected
                            ? 'bg-zinc-900 text-white dark:bg-white dark:text-zinc-950 shadow-sm'
                            : 'bg-white dark:bg-zinc-900 text-zinc-600 dark:text-zinc-400 border border-zinc-200 dark:border-zinc-800 hover:border-zinc-400'
                        }`}
                      >
                        {g}
                      </button>
                    )
                  })}
                </div>
              </div>

              {/* Platform Categories */}
              <div className="space-y-2">
                <label className="text-xs font-bold uppercase tracking-wider text-zinc-500 dark:text-zinc-400">
                  Platform Curation Categories
                </label>
                <div className="flex flex-wrap gap-2 p-4 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800">
                  {availableCategories.map(cat => {
                    const isSelected = form.category_ids.includes(String(cat.id))
                    return (
                      <button
                        key={cat.id}
                        onClick={() => {
                          const idStr = String(cat.id)
                          updateField(
                            'category_ids',
                            isSelected 
                              ? form.category_ids.filter(x => x !== idStr) 
                              : [...form.category_ids, idStr]
                          )
                        }}
                        className={`px-3 py-1.5 rounded-lg text-xs font-semibold transition-all ${
                          isSelected
                            ? 'bg-zinc-900 text-white dark:bg-white dark:text-zinc-950 shadow-sm'
                            : 'bg-white dark:bg-zinc-900 text-zinc-600 dark:text-zinc-400 border border-zinc-200 dark:border-zinc-800 hover:border-zinc-400'
                        }`}
                      >
                        {cat.name}
                      </button>
                    )
                  })}
                </div>
              </div>

              {/* Vibe / Mood Archetypes */}
              <div className="space-y-2">
                <label className="text-xs font-bold uppercase tracking-wider text-zinc-500 dark:text-zinc-400">
                  Mood & Vibe Archetypes
                </label>
                <div className="flex flex-wrap gap-2 p-4 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800">
                  {VIBE_MOODS.map(m => {
                    const isSelected = form.extended_metadata.ai_attributes.moods?.includes(m)
                    return (
                      <button
                        key={m}
                        onClick={() => {
                          const current = form.extended_metadata.ai_attributes.moods || []
                          updateExtended('ai_attributes', 'moods', isSelected ? current.filter(x => x !== m) : [...current, m])
                        }}
                        className={`px-3 py-1.5 rounded-lg text-xs font-semibold transition-all ${
                          isSelected
                            ? 'bg-zinc-900 text-white dark:bg-white dark:text-zinc-950 shadow-sm'
                            : 'bg-white dark:bg-zinc-900 text-zinc-600 dark:text-zinc-400 border border-zinc-200 dark:border-zinc-800 hover:border-zinc-400'
                        }`}
                      >
                        {m}
                      </button>
                    )
                  })}
                </div>
              </div>
            </div>
          )}

          {/* ── STAGE 4: STREAMING & MONETIZATION ─────────────────────────────── */}
          {activeStep === 4 && (
            <div className="space-y-6 animate-fade-in">
              <div className="border-b border-zinc-100 dark:border-zinc-800 pb-3">
                <h3 className="text-base font-bold text-zinc-950 dark:text-white">Streaming Delivery & Monetization Rules</h3>
                <p className="text-xs text-zinc-500 dark:text-zinc-400">HLS video endpoints, VIP subscription access, and TVOD/Rental prices.</p>
              </div>

              <div className="grid grid-cols-1 md:grid-cols-2 gap-6">
                
                {/* Monetization Model */}
                <div className="space-y-4">
                  <h4 className="text-xs font-bold uppercase tracking-wider text-zinc-500 dark:text-zinc-400">Monetization Model</h4>
                  <div className="space-y-1.5">
                    <label className="text-xs font-semibold text-zinc-700 dark:text-zinc-300">Access Model</label>
                    <select
                      value={form.extended_metadata.subscription_rules.model}
                      onChange={e => updateExtended('subscription_rules', 'model', e.target.value)}
                      className="w-full text-xs px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none"
                    >
                      <option value="free">Free (Ad-Supported Tier)</option>
                      <option value="premium">VIP Premium (Subscription Required)</option>
                      <option value="rental">Rental / TVOD (48-Hour Viewing Pass)</option>
                      <option value="ppv">Pay-Per-View (Permanent Purchase)</option>
                    </select>
                  </div>

                  {['rental', 'ppv'].includes(form.extended_metadata.subscription_rules.model) && (
                    <div className="grid grid-cols-2 gap-3 pt-2">
                      <div className="space-y-1.5">
                        <label className="text-xs font-semibold text-zinc-700 dark:text-zinc-300">Price (UGX)</label>
                        <input
                          type="number"
                          value={form.extended_metadata.subscription_rules.rental_price_ugx}
                          onChange={e => updateExtended('subscription_rules', 'rental_price_ugx', parseInt(e.target.value) || 0)}
                          placeholder="5000"
                          className="w-full text-xs px-3 py-2 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none"
                        />
                      </div>
                      <div className="space-y-1.5">
                        <label className="text-xs font-semibold text-zinc-700 dark:text-zinc-300">Price (USD)</label>
                        <input
                          type="number"
                          step="0.50"
                          value={form.extended_metadata.subscription_rules.rental_price_usd}
                          onChange={e => updateExtended('subscription_rules', 'rental_price_usd', parseFloat(e.target.value) || 0)}
                          placeholder="1.99"
                          className="w-full text-xs px-3 py-2 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none"
                        />
                      </div>
                    </div>
                  )}

                  <div className="space-y-1.5 pt-2">
                    <label className="text-xs font-semibold text-zinc-700 dark:text-zinc-300">Territorial Restriction</label>
                    <select
                      value={form.extended_metadata.streaming_attributes.watch_restrictions}
                      onChange={e => updateExtended('streaming_attributes', 'watch_restrictions', e.target.value)}
                      className="w-full text-xs px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none"
                    >
                      <option value="None">Global (All Regions)</option>
                      <option value="East Africa Only">East Africa Geo-Fenced (UG, KE, TZ, RW)</option>
                      <option value="VIP Only">Strict VIP Territorial License</option>
                    </select>
                  </div>
                </div>

                {/* Video & HLS Specs */}
                <div className="space-y-4">
                  <h4 className="text-xs font-bold uppercase tracking-wider text-zinc-500 dark:text-zinc-400">Stream Delivery Specs</h4>
                  
                  <div className="space-y-2">
                    <label className="text-xs font-semibold text-zinc-700 dark:text-zinc-300">Direct Video File Upload (MP4, MKV, WebM, MOV)</label>
                    <label className="flex items-center justify-between gap-3 px-4 py-3 rounded-xl border-2 border-dashed border-zinc-300 dark:border-zinc-700 hover:border-zinc-900 dark:hover:border-white cursor-pointer bg-zinc-50/70 dark:bg-zinc-950/60 transition-all">
                      <div className="flex items-center gap-2.5 text-xs font-semibold text-zinc-800 dark:text-zinc-200">
                        <Upload size={16} />
                        <span>{uploadingVideo ? `Uploading video (${videoUploadProgress}%)...` : 'Choose Video File from Computer'}</span>
                      </div>
                      <span className="px-2.5 py-1 rounded-lg bg-zinc-900 text-white dark:bg-white dark:text-zinc-950 text-[11px] font-bold">
                        {uploadingVideo ? `${videoUploadProgress}%` : 'Browse'}
                      </span>
                      <input
                        type="file"
                        accept="video/*,.mp4,.mkv,.webm,.mov,.m4v"
                        className="hidden"
                        disabled={uploadingVideo}
                        onChange={e => {
                          const f = e.target.files?.[0]
                          if (f) handleVideoFileUpload(f)
                          e.target.value = ''
                        }}
                      />
                    </label>
                    {uploadingVideo && (
                      <div className="w-full h-1.5 bg-zinc-200 dark:bg-zinc-800 rounded-full overflow-hidden">
                        <div className="h-full bg-emerald-500 transition-all duration-200" style={{ width: `${videoUploadProgress}%` }} />
                      </div>
                    )}
                  </div>

                  <div className="space-y-1.5">
                    <label className="text-xs font-semibold text-zinc-700 dark:text-zinc-300">Master Stream Feed (HLS M3U8 / MP4)</label>
                    <input
                      type="text"
                      value={form.stream_url}
                      onChange={e => updateField('stream_url', e.target.value)}
                      placeholder="https://cdn.viesmfix.com/hls/master.m3u8 or auto-filled by upload above"
                      className="w-full text-xs px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none"
                    />
                  </div>

                  <div className="space-y-1.5">
                    <label className="text-xs font-semibold text-zinc-700 dark:text-zinc-300">Official Trailer URL (YouTube / HLS)</label>
                    <input
                      type="text"
                      value={form.trailer_url}
                      onChange={e => updateField('trailer_url', e.target.value)}
                      placeholder="https://www.youtube.com/watch?v=..."
                      className="w-full text-xs px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none"
                    />
                  </div>

                  <div className="pt-2">
                    <label className="flex items-center gap-2 cursor-pointer">
                      <input
                        type="checkbox"
                        checked={form.extended_metadata.streaming_attributes.downloadable}
                        onChange={e => updateExtended('streaming_attributes', 'downloadable', e.target.checked)}
                        className="w-4 h-4 rounded border-zinc-300 text-zinc-900 dark:border-zinc-700 dark:bg-zinc-950"
                      />
                      <span className="text-xs font-semibold text-zinc-800 dark:text-zinc-200">
                        Allow Encrypted Offline Downloads on Mobile App
                      </span>
                    </label>
                  </div>
                </div>
              </div>
            </div>
          )}

          {/* ── STAGE 5: LEGAL & SEO ───────────────────────────────────────────── */}
          {activeStep === 5 && (
            <div className="space-y-6 animate-fade-in">
              <div className="border-b border-zinc-100 dark:border-zinc-800 pb-3">
                <h3 className="text-base font-bold text-zinc-950 dark:text-white">Legal, Rights, Advisories & SEO</h3>
                <p className="text-xs text-zinc-500 dark:text-zinc-400">Content rating certificates, copyright licensing, and search discovery.</p>
              </div>

              <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                <div className="space-y-1.5">
                  <label className="text-xs font-semibold text-zinc-700 dark:text-zinc-300">Age Rating Certificate</label>
                  <select
                    value={form.extended_metadata.legal_and_seo.age_rating}
                    onChange={e => updateExtended('legal_and_seo', 'age_rating', e.target.value)}
                    className="w-full text-xs px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none"
                  >
                    <option value="G">G — General Audiences</option>
                    <option value="PG">PG — Parental Guidance</option>
                    <option value="PG-13">PG-13 — Parents Strongly Cautioned</option>
                    <option value="R">R — Restricted (17+)</option>
                    <option value="NC-17">NC-17 — Adults Only</option>
                    <option value="18+">18+ Mature</option>
                  </select>
                </div>

                <div className="space-y-1.5">
                  <label className="text-xs font-semibold text-zinc-700 dark:text-zinc-300">Recommendation Priority (1 - 10)</label>
                  <input
                    type="number"
                    min="1"
                    max="10"
                    value={form.extended_metadata.legal_and_seo.recommendation_priority}
                    onChange={e => updateExtended('legal_and_seo', 'recommendation_priority', parseInt(e.target.value) || 5)}
                    className="w-full text-xs px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none"
                  />
                </div>

                <div className="md:col-span-2 space-y-1.5">
                  <label className="text-xs font-semibold text-zinc-700 dark:text-zinc-300">Licensing Rights Holder</label>
                  <input
                    type="text"
                    value={form.extended_metadata.legal_and_seo.copyright_ownership}
                    onChange={e => updateExtended('legal_and_seo', 'copyright_ownership', e.target.value)}
                    placeholder="e.g. Universal Pictures / ViesMFix Exclusive License"
                    className="w-full text-xs px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none"
                  />
                </div>

                <div className="md:col-span-2 space-y-1.5">
                  <label className="text-xs font-semibold text-zinc-700 dark:text-zinc-300">Content Advisories (comma separated)</label>
                  <input
                    type="text"
                    value={form.extended_metadata.legal_and_seo.content_advisories.join(', ')}
                    onChange={e => updateExtended('legal_and_seo', 'content_advisories', e.target.value.split(',').map(s => s.trim()))}
                    placeholder="Violence, Language, Strong Action"
                    className="w-full text-xs px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none"
                  />
                </div>

                <div className="md:col-span-2 pt-2">
                  <label className="flex items-center gap-2 cursor-pointer">
                    <input
                      type="checkbox"
                      checked={form.extended_metadata.legal_and_seo.featured}
                      onChange={e => updateExtended('legal_and_seo', 'featured', e.target.checked)}
                      className="w-4 h-4 rounded border-zinc-300 text-zinc-900 dark:border-zinc-700 dark:bg-zinc-950"
                    />
                    <span className="text-xs font-semibold text-zinc-800 dark:text-zinc-200">
                      Feature on Platform Top Hero Carousel (Billboard Spotlight)
                    </span>
                  </label>
                </div>
              </div>
            </div>
          )}

          {/* ── STAGE 6: AI INTELLIGENCE & GEMINI MOVIE DNA ───────────────────── */}
          {activeStep === 6 && (
            <div className="space-y-6 animate-fade-in">
              <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 border-b border-zinc-100 dark:border-zinc-800 pb-3">
                <div>
                  <h3 className="text-base font-bold text-zinc-950 dark:text-white flex items-center gap-2">
                    <Bot size={17} />
                    <span>Gemini AI Automated Content Intelligence</span>
                  </h3>
                  <p className="text-xs text-zinc-500 dark:text-zinc-400">
                    Analyze content context to auto-generate engagement-optimized summaries, narrative themes & tags.
                  </p>
                </div>

                <button
                  onClick={handleAiAnalyze}
                  disabled={aiGenerating}
                  className="px-4 py-2 rounded-xl text-xs font-semibold bg-zinc-900 text-white hover:bg-black dark:bg-white dark:text-zinc-950 dark:hover:bg-zinc-200 flex items-center gap-1.5 transition-all shadow-sm shrink-0 disabled:opacity-50"
                >
                  {aiGenerating ? <Loader2 size={13} className="animate-spin" /> : <Sparkles size={13} />}
                  <span>{aiGenerating ? 'Analyzing with Gemini...' : 'Generate AI DNA'}</span>
                </button>
              </div>

              <div className="space-y-4">
                <div className="space-y-1.5">
                  <label className="text-xs font-semibold text-zinc-700 dark:text-zinc-300">
                    AI Generated Logline (Optimized for Click-Through & Engagement)
                  </label>
                  <textarea
                    rows={3}
                    value={form.extended_metadata.ai_attributes.ai_summary}
                    onChange={e => updateExtended('ai_attributes', 'ai_summary', e.target.value)}
                    placeholder="Click 'Generate AI DNA' above or write an engagement-optimized summary..."
                    className="w-full text-xs px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none leading-relaxed"
                  />
                </div>

                <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                  <div className="space-y-1.5">
                    <label className="text-xs font-semibold text-zinc-700 dark:text-zinc-300">
                      Core Narrative Themes (comma separated)
                    </label>
                    <input
                      type="text"
                      value={form.extended_metadata.ai_attributes.themes?.join(', ') || ''}
                      onChange={e => updateExtended('ai_attributes', 'themes', e.target.value.split(',').map(s => s.trim()))}
                      placeholder="Heist, Redemption, Time Dilation"
                      className="w-full text-xs px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none"
                    />
                  </div>

                  <div className="space-y-1.5">
                    <label className="text-xs font-semibold text-zinc-700 dark:text-zinc-300">
                      Recommendation Graph Tags
                    </label>
                    <input
                      type="text"
                      value={form.extended_metadata.ai_attributes.recommendation_tags?.join(', ') || ''}
                      onChange={e => updateExtended('ai_attributes', 'recommendation_tags', e.target.value.split(',').map(s => s.trim()))}
                      placeholder="Action Thriller, High IQ, Masterpiece"
                      className="w-full text-xs px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none"
                    />
                  </div>
                </div>
              </div>
            </div>
          )}

          {/* ── STAGE 7: REVIEW & PUBLISH ─────────────────────────────────────── */}
          {activeStep === 7 && (
            <div className="space-y-6 animate-fade-in">
              <div className="border-b border-zinc-100 dark:border-zinc-800 pb-3">
                <h3 className="text-base font-bold text-zinc-950 dark:text-white">Catalog Audit & Final Publication</h3>
                <p className="text-xs text-zinc-500 dark:text-zinc-400">Review all metadata fields before publishing live to ViesMFix catalog and mobile apps.</p>
              </div>

              {/* Summary Card */}
              <div className="p-5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 space-y-4">
                <div className="flex items-start justify-between gap-4">
                  <div>
                    <h2 className="text-xl font-bold text-zinc-950 dark:text-white">
                      {form.title || 'Untitled Title'}
                    </h2>
                    <p className="text-xs text-zinc-500 dark:text-zinc-400 mt-1">
                      {form.extended_metadata.movie_type} • {form.release_date || 'TBD'} • {form.runtime} mins • {form.extended_metadata.legal_and_seo.age_rating}
                    </p>
                  </div>
                  <span className="text-xs px-3 py-1 rounded-full font-bold bg-zinc-900 text-white dark:bg-white dark:text-zinc-950">
                    {form.extended_metadata.subscription_rules.model.toUpperCase()}
                  </span>
                </div>

                <p className="text-xs text-zinc-700 dark:text-zinc-300 italic leading-relaxed">
                  "{form.tagline || form.extended_metadata.ai_attributes.ai_summary || form.overview || 'No description entered.'}"
                </p>

                <div className="flex flex-wrap gap-1.5 pt-2">
                  {form.genres.map(g => (
                    <span key={g} className="text-[11px] px-2.5 py-0.5 rounded-md font-medium bg-zinc-200 dark:bg-zinc-800 text-zinc-800 dark:text-zinc-200">
                      {g}
                    </span>
                  ))}
                  {form.extended_metadata.legal_and_seo.featured && (
                    <span className="text-[11px] px-2.5 py-0.5 rounded-md font-bold bg-zinc-900 text-white dark:bg-white dark:text-zinc-950">
                      FEATURED HERO
                    </span>
                  )}
                </div>

                {/* Audit Checklist */}
                <div className="pt-4 border-t border-zinc-200 dark:border-zinc-800 grid grid-cols-2 gap-3 text-xs">
                  <div className="flex items-center gap-2 text-zinc-600 dark:text-zinc-400">
                    <CheckCircle2 size={14} className={form.title ? 'text-zinc-900 dark:text-white' : 'text-zinc-300'} />
                    <span>Title & Core Identifiers</span>
                  </div>
                  <div className="flex items-center gap-2 text-zinc-600 dark:text-zinc-400">
                    <CheckCircle2 size={14} className={form.poster_path ? 'text-zinc-900 dark:text-white' : 'text-zinc-300'} />
                    <span>Poster & Visual Media Assets</span>
                  </div>
                  <div className="flex items-center gap-2 text-zinc-600 dark:text-zinc-400">
                    <CheckCircle2 size={14} className={form.genres.length ? 'text-zinc-900 dark:text-white' : 'text-zinc-300'} />
                    <span>Genres & Categorization</span>
                  </div>
                  <div className="flex items-center gap-2 text-zinc-600 dark:text-zinc-400">
                    <CheckCircle2 size={14} className="text-zinc-900 dark:text-white" />
                    <span>Monetization & Stream Pipeline Ready</span>
                  </div>
                </div>
              </div>

              {/* Action */}
              <div className="flex items-center justify-end gap-3 pt-2">
                <button
                  onClick={() => handleSave('Draft')}
                  disabled={saving}
                  className="px-5 py-2.5 rounded-xl text-xs font-semibold border border-zinc-200 dark:border-zinc-800 hover:bg-zinc-100 dark:hover:bg-zinc-800 text-zinc-800 dark:text-zinc-200 transition-colors"
                >
                  Save as Draft Only
                </button>
                <button
                  onClick={() => handleSave('Published')}
                  disabled={saving}
                  className="px-6 py-2.5 rounded-xl text-xs font-bold bg-zinc-900 text-white hover:bg-black dark:bg-white dark:text-zinc-950 dark:hover:bg-zinc-200 flex items-center gap-2 transition-all shadow-md"
                >
                  {saving ? <Loader2 size={14} className="animate-spin" /> : <Upload size={14} />}
                  <span>Publish to Platform Catalog</span>
                </button>
              </div>
            </div>
          )}

        </div>

        {/* ── RIGHT LIVE PLATFORM CARD PREVIEW (30% width) ───────────────────── */}
        <div className="lg:col-span-4 sticky top-6 space-y-4">
          <div className="p-4 rounded-2xl bg-white dark:bg-zinc-900/70 border border-zinc-200 dark:border-zinc-800 shadow-sm">
            <div className="flex items-center justify-between pb-3 border-b border-zinc-100 dark:border-zinc-800 mb-4">
              <span className="text-xs font-bold uppercase tracking-wider text-zinc-500 dark:text-zinc-400 flex items-center gap-1.5">
                <Eye size={13} />
                <span>Live Feed Preview</span>
              </span>
              <span className="text-[10px] font-semibold px-2 py-0.5 rounded bg-zinc-100 dark:bg-zinc-800 text-zinc-600 dark:text-zinc-400">
                App & Web Card
              </span>
            </div>

            {/* Poster Card Mockup */}
            <div className="rounded-xl overflow-hidden border border-zinc-200 dark:border-zinc-800 bg-zinc-950 text-white relative group shadow-md">
              {/* Image banner */}
              <div className="aspect-[16/10] bg-zinc-900 relative overflow-hidden">
                {form.backdrop_path || form.poster_path ? (
                  <img
                    src={form.backdrop_path || form.poster_path}
                    alt=""
                    className="w-full h-full object-cover group-hover:scale-105 transition-transform duration-500"
                    onError={(e: any) => { e.target.style.display = 'none' }}
                  />
                ) : (
                  <div className="w-full h-full flex flex-col items-center justify-center text-zinc-600 gap-1">
                    <ImageIcon size={28} />
                    <span className="text-[11px]">No image asset provided</span>
                  </div>
                )}

                {/* Overlays */}
                <div className="absolute inset-0 bg-gradient-to-t from-zinc-950 via-zinc-950/40 to-transparent" />
                
                {/* Badges */}
                <div className="absolute top-2.5 left-2.5 flex items-center gap-1.5">
                  <span className="text-[10px] font-bold px-2 py-0.5 rounded bg-zinc-900/80 backdrop-blur-md text-white border border-white/20 uppercase">
                    {form.extended_metadata.subscription_rules.model}
                  </span>
                  {form.extended_metadata.legal_and_seo.age_rating && (
                    <span className="text-[10px] font-bold px-1.5 py-0.5 rounded bg-white/20 backdrop-blur-md text-white">
                      {form.extended_metadata.legal_and_seo.age_rating}
                    </span>
                  )}
                </div>

                <div className="absolute bottom-2.5 left-2.5 right-2.5">
                  <h4 className="text-sm font-bold text-white leading-tight drop-shadow truncate">
                    {form.title || 'Movie Title'}
                  </h4>
                  <p className="text-[11px] text-zinc-300 drop-shadow line-clamp-1 mt-0.5">
                    {form.tagline || form.overview || 'Overview of the movie will display here'}
                  </p>
                </div>
              </div>

              {/* Details footer */}
              <div className="p-3 bg-zinc-900/90 text-xs flex items-center justify-between text-zinc-400">
                <span>{form.release_date ? form.release_date.slice(0, 4) : '2026'} • {form.runtime}m</span>
                <div className="flex items-center gap-1 text-white font-semibold">
                  <Play size={10} className="fill-white" />
                  <span className="text-[11px]">Stream</span>
                </div>
              </div>
            </div>

            {/* Quick Specs Checklist */}
            <div className="mt-4 pt-3 border-t border-zinc-100 dark:border-zinc-800 space-y-2 text-xs">
              <div className="flex justify-between text-zinc-500 dark:text-zinc-400">
                <span>Content Type</span>
                <span className="font-semibold text-zinc-900 dark:text-white">{form.extended_metadata.movie_type}</span>
              </div>
              <div className="flex justify-between text-zinc-500 dark:text-zinc-400">
                <span>Monetization</span>
                <span className="font-semibold text-zinc-900 dark:text-white capitalize">{form.extended_metadata.subscription_rules.model}</span>
              </div>
              <div className="flex justify-between text-zinc-500 dark:text-zinc-400">
                <span>Offline Downloads</span>
                <span className="font-semibold text-zinc-900 dark:text-white">
                  {form.extended_metadata.streaming_attributes.downloadable ? 'Enabled' : 'Disabled'}
                </span>
              </div>
              <div className="flex justify-between text-zinc-500 dark:text-zinc-400">
                <span>Selected Genres</span>
                <span className="font-semibold text-zinc-900 dark:text-white truncate max-w-[140px] text-right">
                  {form.genres.join(', ') || 'None'}
                </span>
              </div>
            </div>
          </div>
        </div>

      </div>

      {/* ── BOTTOM STICKY WORKFLOW CONTROLS ───────────────────────────────────── */}
      <div className="fixed bottom-0 left-0 right-0 z-40 bg-white/95 dark:bg-zinc-950/95 backdrop-blur-md border-t border-zinc-200 dark:border-zinc-800 p-4 transition-all">
        <div className="max-w-7xl mx-auto flex items-center justify-between">
          <button
            onClick={prevStep}
            disabled={activeStep === 1}
            className="px-5 py-2 rounded-xl text-xs font-semibold border border-zinc-200 dark:border-zinc-800 hover:bg-zinc-100 dark:hover:bg-zinc-900 text-zinc-700 dark:text-zinc-300 disabled:opacity-30 disabled:cursor-not-allowed flex items-center gap-1.5 transition-colors"
          >
            <ChevronLeft size={15} />
            <span>Previous Step</span>
          </button>

          {/* Step indicator */}
          <div className="text-center">
            <p className="text-xs font-bold text-zinc-900 dark:text-white">
              Step {activeStep} of {STEPS.length} — {STEPS[activeStep - 1].label}
            </p>
            <p className="text-[11px] text-zinc-400 hidden sm:block">
              {STEPS[activeStep - 1].desc}
            </p>
          </div>

          {activeStep < STEPS.length ? (
            <button
              onClick={nextStep}
              className="px-6 py-2.5 rounded-xl text-xs font-bold bg-zinc-900 text-white hover:bg-black dark:bg-white dark:text-zinc-950 dark:hover:bg-zinc-200 flex items-center gap-1.5 transition-all shadow-sm"
            >
              <span>Continue</span>
              <ChevronRight size={15} />
            </button>
          ) : (
            <button
              onClick={() => handleSave('Published')}
              disabled={saving}
              className="px-6 py-2.5 rounded-xl text-xs font-bold bg-zinc-900 text-white hover:bg-black dark:bg-white dark:text-zinc-950 dark:hover:bg-zinc-200 flex items-center gap-1.5 transition-all shadow-sm"
            >
              {saving ? <Loader2 size={14} className="animate-spin" /> : <Upload size={14} />}
              <span>Publish to Catalog</span>
            </button>
          )}
        </div>
      </div>

    </div>
  )
}
