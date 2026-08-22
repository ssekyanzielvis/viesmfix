import React, { useState } from 'react'
import { api } from '@/lib/api'
import { 
  X, ChevronRight, ChevronLeft, Sparkles, Film, 
  Users, Tags, HardDrive, DollarSign, ShieldAlert,
  Bot, CheckCircle2, Loader2, Upload, AlertCircle
} from 'lucide-react'

interface MovieUploadWizardProps {
  onClose: () => void
  onSuccess: () => void
  availableCategories: any[]
}

const defaultState = {
  id: '',
  title: '',
  overview: '',
  tagline: '',
  release_date: '',
  runtime: '',
  poster_path: '',
  backdrop_path: '',
  genres: [] as string[],
  category_ids: [] as string[],
  country: '',
  popularity: 0.0,
  vote_average: 0.0,
  vote_count: 0,
  
  extended_metadata: {
    movie_type: 'Movie',
    publication_status: 'Draft',
    visibility: 'Public',
    production_companies: [] as string[],
    studios: [] as string[],
    distributors: [] as string[],
    cast_and_crew: [] as { name: string; role: string; character_name: string }[],
    streaming_attributes: {
      adaptive_formats: ['HLS', 'DASH'],
      video_qualities: ['1080p'],
      audio_formats: ['Stereo'],
      subtitle_languages: [] as string[],
      downloadable: false,
      download_qualities: [] as string[],
      watch_restrictions: 'None'
    },
    subscription_rules: {
      model: 'free',
      rental_price: 0,
      ppv_price: 0,
      currency: 'USD',
      global_disable_subscriptions: false
    },
    legal_and_seo: {
      age_rating: '',
      parental_controls: false,
      content_advisories: [] as string[],
      seo_keywords: [] as string[],
      custom_tags: [] as string[],
      copyright_ownership: '',
      recommendation_priority: 5,
      featured: false
    },
    ai_attributes: {
      ai_summary: '',
      themes: [] as string[],
      moods: [] as string[],
      scene_classifications: [] as string[],
      recommendation_tags: [] as string[]
    }
  }
}

export default function MovieUploadWizard({ onClose, onSuccess, availableCategories }: MovieUploadWizardProps) {
  const [step, setStep] = useState(1)
  const [form, setForm] = useState(defaultState)
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState('')
  const [aiGenerating, setAiGenerating] = useState(false)

  const updateForm = (key: string, value: any) => setForm(prev => ({ ...prev, [key]: value }))
  
  const updateExtended = (section: keyof typeof defaultState.extended_metadata, key: string, value: any) => {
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

  const handleAiAnalyze = async () => {
    if (!form.title || !form.overview) {
      setError('Title and Overview are required for AI Analysis')
      return
    }
    setAiGenerating(true)
    setError('')
    try {
      const res = await api.post('/admin/catalog/ai-analyze', {
        title: form.title,
        overview: form.overview,
        genres: form.genres.join(', ')
      })
      if (res.data.success && res.data.data) {
        setForm(prev => ({
          ...prev,
          extended_metadata: {
            ...prev.extended_metadata,
            ai_attributes: {
              ...prev.extended_metadata.ai_attributes,
              ...res.data.data
            }
          }
        }))
      }
    } catch (err: any) {
      setError(err?.response?.data?.detail || 'AI Analysis failed')
    } finally {
      setAiGenerating(false)
    }
  }

  const handleSubmit = async () => {
    setLoading(true)
    setError('')
    try {
      const payloadId = form.id ? parseInt(form.id) : Math.floor(Math.random() * 900000) + 100000
      
      const payload = {
        ...form,
        id: payloadId,
        runtime: form.runtime ? parseInt(form.runtime.toString()) : 0,
        popularity: parseFloat(form.popularity.toString()) || 0,
        vote_average: parseFloat(form.vote_average.toString()) || 0,
        genres: form.genres.map(g => ({ id: Math.floor(Math.random() * 100), name: g }))
      }

      await api.post('/admin/catalog/movies', payload)
      onSuccess()
    } catch (err: any) {
      setError(err?.response?.data?.detail || 'Failed to publish movie.')
    } finally {
      setLoading(false)
    }
  }

  const steps = [
    { num: 1, label: 'Basic Info', icon: <Film size={18} /> },
    { num: 2, label: 'Origins & Cast', icon: <Users size={18} /> },
    { num: 3, label: 'Categorization', icon: <Tags size={18} /> },
    { num: 4, label: 'Streaming & Monetization', icon: <DollarSign size={18} /> },
    { num: 5, label: 'Legal & SEO', icon: <ShieldAlert size={18} /> },
    { num: 6, label: 'AI Analysis', icon: <Bot size={18} /> },
    { num: 7, label: 'Preview & Publish', icon: <CheckCircle2 size={18} /> },
  ]

  const nextStep = () => setStep(s => Math.min(s + 1, steps.length))
  const prevStep = () => setStep(s => Math.max(s - 1, 1))

  return (
    <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/80 backdrop-blur-sm overflow-y-auto py-10">
      <div className="bg-gray-900 border border-gray-800 rounded-xl shadow-2xl w-full max-w-5xl overflow-hidden flex flex-col max-h-[90vh]">
        
        {/* Header */}
        <div className="px-6 py-4 border-b border-gray-800 flex justify-between items-center bg-gray-800/50">
          <h2 className="text-xl font-bold flex items-center gap-2 text-white">
            <Sparkles className="text-blue-400" />
            Comprehensive Content Workflow
          </h2>
          <button onClick={onClose} className="p-2 hover:bg-gray-700 rounded-lg text-gray-400 hover:text-white transition-colors">
            <X size={20} />
          </button>
        </div>

        {/* Progress Bar */}
        <div className="flex border-b border-gray-800 bg-gray-900/50 overflow-x-auto hide-scrollbar">
          {steps.map(s => (
            <button
              key={s.num}
              onClick={() => setStep(s.num)}
              className={`flex items-center gap-2 px-6 py-4 whitespace-nowrap border-b-2 transition-colors ${
                step === s.num ? 'border-blue-500 text-blue-400 bg-blue-500/10' : 'border-transparent text-gray-400 hover:text-gray-300 hover:bg-gray-800'
              }`}
            >
              {s.icon}
              <span className="font-medium">{s.label}</span>
            </button>
          ))}
        </div>

        {/* Content Area */}
        <div className="flex-1 overflow-y-auto p-6 scroll-smooth">
          {error && (
            <div className="mb-6 p-4 bg-red-500/10 border border-red-500/50 text-red-400 rounded-lg flex items-start gap-3">
              <AlertCircle className="shrink-0 mt-0.5" size={18} />
              <p>{error}</p>
            </div>
          )}

          {step === 1 && (
            <div className="space-y-6 animate-in fade-in slide-in-from-right-4">
              <h3 className="text-lg font-semibold text-white border-b border-gray-800 pb-2">Basic Information</h3>
              <div className="grid grid-cols-2 gap-4">
                <div className="space-y-1">
                  <label className="text-sm text-gray-400">Unique ID (TMDB ID or auto-generated)</label>
                  <input type="text" value={form.id} onChange={e => updateForm('id', e.target.value)} className="w-full bg-gray-800 border border-gray-700 rounded-lg px-4 py-2 text-white outline-none focus:border-blue-500" placeholder="e.g. 27205" />
                </div>
                <div className="space-y-1">
                  <label className="text-sm text-gray-400">Content Type</label>
                  <select value={form.extended_metadata.movie_type} onChange={e => updateExtended('extended_metadata' as any, 'movie_type', e.target.value)} className="w-full bg-gray-800 border border-gray-700 rounded-lg px-4 py-2 text-white outline-none focus:border-blue-500">
                    {['Movie', 'Series', 'Documentary', 'Animation', 'Short Film', 'Live Event'].map(t => <option key={t}>{t}</option>)}
                  </select>
                </div>
                <div className="col-span-2 space-y-1">
                  <label className="text-sm text-gray-400">Title</label>
                  <input type="text" value={form.title} onChange={e => updateForm('title', e.target.value)} className="w-full bg-gray-800 border border-gray-700 rounded-lg px-4 py-2 text-white outline-none focus:border-blue-500" />
                </div>
                <div className="col-span-2 space-y-1">
                  <label className="text-sm text-gray-400">Tagline</label>
                  <input type="text" value={form.tagline} onChange={e => updateForm('tagline', e.target.value)} className="w-full bg-gray-800 border border-gray-700 rounded-lg px-4 py-2 text-white outline-none focus:border-blue-500" />
                </div>
                <div className="col-span-2 space-y-1">
                  <label className="text-sm text-gray-400">Overview / Description</label>
                  <textarea rows={4} value={form.overview} onChange={e => updateForm('overview', e.target.value)} className="w-full bg-gray-800 border border-gray-700 rounded-lg px-4 py-2 text-white outline-none focus:border-blue-500" />
                </div>
                <div className="space-y-1">
                  <label className="text-sm text-gray-400">Release Date</label>
                  <input type="date" value={form.release_date} onChange={e => updateForm('release_date', e.target.value)} className="w-full bg-gray-800 border border-gray-700 rounded-lg px-4 py-2 text-white outline-none focus:border-blue-500" />
                </div>
                <div className="space-y-1">
                  <label className="text-sm text-gray-400">Runtime (minutes)</label>
                  <input type="number" value={form.runtime} onChange={e => updateForm('runtime', e.target.value)} className="w-full bg-gray-800 border border-gray-700 rounded-lg px-4 py-2 text-white outline-none focus:border-blue-500" />
                </div>
                <div className="space-y-1">
                  <label className="text-sm text-gray-400">Poster URL</label>
                  <input type="text" value={form.poster_path} onChange={e => updateForm('poster_path', e.target.value)} className="w-full bg-gray-800 border border-gray-700 rounded-lg px-4 py-2 text-white outline-none focus:border-blue-500" />
                </div>
                <div className="space-y-1">
                  <label className="text-sm text-gray-400">Backdrop URL</label>
                  <input type="text" value={form.backdrop_path} onChange={e => updateForm('backdrop_path', e.target.value)} className="w-full bg-gray-800 border border-gray-700 rounded-lg px-4 py-2 text-white outline-none focus:border-blue-500" />
                </div>
              </div>
            </div>
          )}

          {step === 2 && (
            <div className="space-y-6 animate-in fade-in slide-in-from-right-4">
              <h3 className="text-lg font-semibold text-white border-b border-gray-800 pb-2">Origins & Cast</h3>
              <div className="grid grid-cols-2 gap-4">
                <div className="space-y-1">
                  <label className="text-sm text-gray-400">Country/Region of Origin</label>
                  <input type="text" value={form.country} onChange={e => updateForm('country', e.target.value)} placeholder="e.g. American, Nigerian, Korean" className="w-full bg-gray-800 border border-gray-700 rounded-lg px-4 py-2 text-white outline-none focus:border-blue-500" />
                </div>
                <div className="space-y-1">
                  <label className="text-sm text-gray-400">Production Companies (comma separated)</label>
                  <input type="text" value={form.extended_metadata.production_companies.join(', ')} onChange={e => updateExtended('extended_metadata' as any, 'production_companies', e.target.value.split(',').map(s=>s.trim()))} className="w-full bg-gray-800 border border-gray-700 rounded-lg px-4 py-2 text-white outline-none focus:border-blue-500" />
                </div>
                
                <div className="col-span-2 mt-4">
                  <label className="text-sm text-gray-400 mb-2 block">Cast & Crew Management</label>
                  <div className="bg-gray-800/50 rounded-lg p-4 border border-gray-700 space-y-4">
                    {form.extended_metadata.cast_and_crew.map((member, idx) => (
                      <div key={idx} className="flex gap-2 items-center">
                        <input type="text" placeholder="Name" value={member.name} onChange={e => {
                          const newCast = [...form.extended_metadata.cast_and_crew]; newCast[idx].name = e.target.value; updateExtended('extended_metadata' as any, 'cast_and_crew', newCast)
                        }} className="flex-1 bg-gray-800 border border-gray-700 rounded px-3 py-1.5 text-white text-sm outline-none focus:border-blue-500" />
                        <input type="text" placeholder="Role (e.g. Director, Actor)" value={member.role} onChange={e => {
                          const newCast = [...form.extended_metadata.cast_and_crew]; newCast[idx].role = e.target.value; updateExtended('extended_metadata' as any, 'cast_and_crew', newCast)
                        }} className="w-32 bg-gray-800 border border-gray-700 rounded px-3 py-1.5 text-white text-sm outline-none focus:border-blue-500" />
                        <input type="text" placeholder="Character Name" value={member.character_name} onChange={e => {
                          const newCast = [...form.extended_metadata.cast_and_crew]; newCast[idx].character_name = e.target.value; updateExtended('extended_metadata' as any, 'cast_and_crew', newCast)
                        }} className="flex-1 bg-gray-800 border border-gray-700 rounded px-3 py-1.5 text-white text-sm outline-none focus:border-blue-500" />
                        <button onClick={() => {
                          const newCast = form.extended_metadata.cast_and_crew.filter((_, i) => i !== idx); updateExtended('extended_metadata' as any, 'cast_and_crew', newCast)
                        }} className="text-red-400 hover:text-red-300 p-1"><X size={16} /></button>
                      </div>
                    ))}
                    <button onClick={() => {
                       updateExtended('extended_metadata' as any, 'cast_and_crew', [...form.extended_metadata.cast_and_crew, { name: '', role: 'Actor', character_name: '' }])
                    }} className="text-sm text-blue-400 hover:text-blue-300 font-medium">+ Add Cast/Crew Member</button>
                  </div>
                </div>
              </div>
            </div>
          )}

          {step === 3 && (
             <div className="space-y-6 animate-in fade-in slide-in-from-right-4">
              <h3 className="text-lg font-semibold text-white border-b border-gray-800 pb-2">Categorization & Genres</h3>
              <div className="grid grid-cols-2 gap-6">
                <div>
                  <label className="text-sm text-gray-400 mb-2 block">Standard Genres</label>
                  <div className="flex flex-wrap gap-2 bg-gray-800/30 p-4 rounded-lg border border-gray-800">
                    {['Action', 'Adventure', 'Comedy', 'Drama', 'Horror', 'Sci-Fi', 'Thriller', 'Romance', 'Documentary', 'Animation'].map(g => (
                      <button key={g} onClick={() => {
                        const has = form.genres.includes(g)
                        updateForm('genres', has ? form.genres.filter(x => x !== g) : [...form.genres, g])
                      }} className={`px-3 py-1.5 rounded-full text-sm transition-colors ${form.genres.includes(g) ? 'bg-blue-500 text-white' : 'bg-gray-800 text-gray-400 hover:bg-gray-700'}`}>
                        {g}
                      </button>
                    ))}
                  </div>
                </div>
                <div>
                  <label className="text-sm text-gray-400 mb-2 block">Platform Categories</label>
                  <div className="flex flex-wrap gap-2 bg-gray-800/30 p-4 rounded-lg border border-gray-800">
                    {availableCategories.map(c => (
                      <button key={c.id} onClick={() => {
                        const has = form.category_ids.includes(c.id)
                        updateForm('category_ids', has ? form.category_ids.filter(x => x !== c.id) : [...form.category_ids, c.id])
                      }} className={`px-3 py-1.5 rounded-full text-sm transition-colors ${form.category_ids.includes(c.id) ? 'bg-purple-500 text-white' : 'bg-gray-800 text-gray-400 hover:bg-gray-700'}`}>
                        {c.name}
                      </button>
                    ))}
                  </div>
                </div>
              </div>
             </div>
          )}

          {step === 4 && (
            <div className="space-y-6 animate-in fade-in slide-in-from-right-4">
              <h3 className="text-lg font-semibold text-white border-b border-gray-800 pb-2">Streaming & Monetization</h3>
              <div className="grid grid-cols-2 gap-6">
                <div className="space-y-4">
                  <h4 className="text-md font-medium text-gray-300">Monetization Model</h4>
                  <div className="space-y-2">
                    <select value={form.extended_metadata.subscription_rules.model} onChange={e => updateExtended('subscription_rules', 'model', e.target.value)} className="w-full bg-gray-800 border border-gray-700 rounded-lg px-4 py-2 text-white outline-none focus:border-blue-500">
                      <option value="free">Free (Ad-supported)</option>
                      <option value="premium">Premium (Subscription Required)</option>
                      <option value="rental">Rental (Time-limited)</option>
                      <option value="ppv">Pay-Per-View (Permanent purchase)</option>
                    </select>
                  </div>
                  {['rental', 'ppv'].includes(form.extended_metadata.subscription_rules.model) && (
                    <div className="flex gap-4">
                      <div className="space-y-1 flex-1">
                        <label className="text-sm text-gray-400">Price</label>
                        <input type="number" step="0.01" value={form.extended_metadata.subscription_rules.rental_price} onChange={e => updateExtended('subscription_rules', 'rental_price', parseFloat(e.target.value))} className="w-full bg-gray-800 border border-gray-700 rounded-lg px-4 py-2 text-white outline-none focus:border-blue-500" />
                      </div>
                      <div className="space-y-1">
                        <label className="text-sm text-gray-400">Currency</label>
                        <select value={form.extended_metadata.subscription_rules.currency} onChange={e => updateExtended('subscription_rules', 'currency', e.target.value)} className="w-full bg-gray-800 border border-gray-700 rounded-lg px-4 py-2 text-white outline-none focus:border-blue-500">
                          <option value="USD">USD</option>
                          <option value="EUR">EUR</option>
                          <option value="UGX">UGX</option>
                        </select>
                      </div>
                    </div>
                  )}
                </div>
                
                <div className="space-y-4">
                  <h4 className="text-md font-medium text-gray-300">Streaming Attributes</h4>
                  <div className="space-y-2">
                    <label className="flex items-center gap-2 cursor-pointer">
                      <input type="checkbox" checked={form.extended_metadata.streaming_attributes.downloadable} onChange={e => updateExtended('streaming_attributes', 'downloadable', e.target.checked)} className="rounded border-gray-700 bg-gray-800 text-blue-500 focus:ring-blue-500" />
                      <span className="text-sm text-gray-300">Allow Offline Downloads</span>
                    </label>
                    <div className="space-y-1 mt-4">
                      <label className="text-sm text-gray-400">Available Qualities (comma separated)</label>
                      <input type="text" value={form.extended_metadata.streaming_attributes.video_qualities.join(', ')} onChange={e => updateExtended('streaming_attributes', 'video_qualities', e.target.value.split(',').map(s=>s.trim()))} className="w-full bg-gray-800 border border-gray-700 rounded-lg px-4 py-2 text-white outline-none focus:border-blue-500" placeholder="480p, 720p, 1080p, 4K" />
                    </div>
                    <div className="space-y-1">
                      <label className="text-sm text-gray-400">Audio Formats</label>
                      <input type="text" value={form.extended_metadata.streaming_attributes.audio_formats.join(', ')} onChange={e => updateExtended('streaming_attributes', 'audio_formats', e.target.value.split(',').map(s=>s.trim()))} className="w-full bg-gray-800 border border-gray-700 rounded-lg px-4 py-2 text-white outline-none focus:border-blue-500" placeholder="Stereo, Dolby Atmos" />
                    </div>
                  </div>
                </div>
              </div>
            </div>
          )}

          {step === 5 && (
            <div className="space-y-6 animate-in fade-in slide-in-from-right-4">
              <h3 className="text-lg font-semibold text-white border-b border-gray-800 pb-2">Legal, Advisories & SEO</h3>
              <div className="grid grid-cols-2 gap-6">
                <div className="space-y-4">
                  <div className="space-y-1">
                    <label className="text-sm text-gray-400">Age Rating</label>
                    <select value={form.extended_metadata.legal_and_seo.age_rating} onChange={e => updateExtended('legal_and_seo', 'age_rating', e.target.value)} className="w-full bg-gray-800 border border-gray-700 rounded-lg px-4 py-2 text-white outline-none focus:border-blue-500">
                      {['', 'G', 'PG', 'PG-13', 'R', 'NC-17', 'TV-Y', 'TV-14', 'TV-MA', '18+'].map(r => <option key={r} value={r}>{r}</option>)}
                    </select>
                  </div>
                  <div className="space-y-1">
                    <label className="text-sm text-gray-400">Content Advisories (comma separated)</label>
                    <input type="text" value={form.extended_metadata.legal_and_seo.content_advisories.join(', ')} onChange={e => updateExtended('legal_and_seo', 'content_advisories', e.target.value.split(',').map(s=>s.trim()))} className="w-full bg-gray-800 border border-gray-700 rounded-lg px-4 py-2 text-white outline-none focus:border-blue-500" placeholder="Violence, Nudity, Strong Language" />
                  </div>
                  <div className="space-y-1">
                    <label className="text-sm text-gray-400">SEO Keywords (comma separated)</label>
                    <input type="text" value={form.extended_metadata.legal_and_seo.seo_keywords.join(', ')} onChange={e => updateExtended('legal_and_seo', 'seo_keywords', e.target.value.split(',').map(s=>s.trim()))} className="w-full bg-gray-800 border border-gray-700 rounded-lg px-4 py-2 text-white outline-none focus:border-blue-500" />
                  </div>
                </div>
                <div className="space-y-4">
                  <div className="space-y-1">
                    <label className="text-sm text-gray-400">Licensing Info / Copyright</label>
                    <input type="text" value={form.extended_metadata.legal_and_seo.copyright_ownership} onChange={e => updateExtended('legal_and_seo', 'copyright_ownership', e.target.value)} className="w-full bg-gray-800 border border-gray-700 rounded-lg px-4 py-2 text-white outline-none focus:border-blue-500" placeholder="e.g. Warner Bros. Pictures" />
                  </div>
                  <div className="space-y-1">
                    <label className="text-sm text-gray-400">Recommendation Priority (1-10)</label>
                    <input type="number" min="1" max="10" value={form.extended_metadata.legal_and_seo.recommendation_priority} onChange={e => updateExtended('legal_and_seo', 'recommendation_priority', parseInt(e.target.value))} className="w-full bg-gray-800 border border-gray-700 rounded-lg px-4 py-2 text-white outline-none focus:border-blue-500" />
                  </div>
                  <label className="flex items-center gap-2 cursor-pointer mt-4">
                    <input type="checkbox" checked={form.extended_metadata.legal_and_seo.featured} onChange={e => updateExtended('legal_and_seo', 'featured', e.target.checked)} className="rounded border-gray-700 bg-gray-800 text-blue-500 focus:ring-blue-500" />
                    <span className="text-sm text-gray-300">Feature on Homepage Carousel</span>
                  </label>
                </div>
              </div>
            </div>
          )}

          {step === 6 && (
            <div className="space-y-6 animate-in fade-in slide-in-from-right-4">
              <h3 className="text-lg font-semibold text-white border-b border-gray-800 pb-2 flex justify-between items-center">
                <span>AI Automated Analysis</span>
                <button 
                  onClick={handleAiAnalyze}
                  disabled={aiGenerating}
                  className="flex items-center gap-2 bg-gradient-to-r from-purple-600 to-blue-600 hover:from-purple-500 hover:to-blue-500 px-4 py-1.5 rounded-lg text-sm font-medium transition-all shadow-lg disabled:opacity-50"
                >
                  {aiGenerating ? <Loader2 size={16} className="animate-spin" /> : <Sparkles size={16} />}
                  {aiGenerating ? 'Analyzing Content...' : 'Generate AI Metadata'}
                </button>
              </h3>

              <div className="grid grid-cols-2 gap-6 bg-gray-800/30 p-6 rounded-xl border border-gray-800">
                <div className="col-span-2 space-y-1">
                  <label className="text-sm text-gray-400">AI Generated Summary (Optimized for Engagement)</label>
                  <textarea rows={3} value={form.extended_metadata.ai_attributes.ai_summary} onChange={e => updateExtended('ai_attributes', 'ai_summary', e.target.value)} className="w-full bg-gray-900 border border-gray-700 rounded-lg px-4 py-2 text-white outline-none focus:border-blue-500" />
                </div>
                
                <div className="space-y-1">
                  <label className="text-sm text-gray-400">Themes</label>
                  <input type="text" value={form.extended_metadata.ai_attributes.themes?.join(', ')} onChange={e => updateExtended('ai_attributes', 'themes', e.target.value.split(',').map(s=>s.trim()))} className="w-full bg-gray-900 border border-gray-700 rounded-lg px-4 py-2 text-white outline-none focus:border-blue-500" />
                </div>
                <div className="space-y-1">
                  <label className="text-sm text-gray-400">Moods</label>
                  <input type="text" value={form.extended_metadata.ai_attributes.moods?.join(', ')} onChange={e => updateExtended('ai_attributes', 'moods', e.target.value.split(',').map(s=>s.trim()))} className="w-full bg-gray-900 border border-gray-700 rounded-lg px-4 py-2 text-white outline-none focus:border-blue-500" />
                </div>
                <div className="space-y-1">
                  <label className="text-sm text-gray-400">Scene Classifications</label>
                  <input type="text" value={form.extended_metadata.ai_attributes.scene_classifications?.join(', ')} onChange={e => updateExtended('ai_attributes', 'scene_classifications', e.target.value.split(',').map(s=>s.trim()))} className="w-full bg-gray-900 border border-gray-700 rounded-lg px-4 py-2 text-white outline-none focus:border-blue-500" />
                </div>
                <div className="space-y-1">
                  <label className="text-sm text-gray-400">Recommendation Tags</label>
                  <input type="text" value={form.extended_metadata.ai_attributes.recommendation_tags?.join(', ')} onChange={e => updateExtended('ai_attributes', 'recommendation_tags', e.target.value.split(',').map(s=>s.trim()))} className="w-full bg-gray-900 border border-gray-700 rounded-lg px-4 py-2 text-white outline-none focus:border-blue-500" />
                </div>
              </div>
            </div>
          )}

          {step === 7 && (
            <div className="space-y-6 animate-in fade-in slide-in-from-right-4">
               <h3 className="text-lg font-semibold text-white border-b border-gray-800 pb-2">Final Review & Publish</h3>
               
               <div className="bg-gray-800/30 p-6 rounded-xl border border-gray-800 space-y-4">
                  <h1 className="text-3xl font-bold text-white">{form.title || 'Untitled Movie'}</h1>
                  <p className="text-gray-400 text-sm">{form.extended_metadata.movie_type} • {form.release_date} • {form.runtime} mins • {form.extended_metadata.legal_and_seo.age_rating}</p>
                  
                  <div className="flex gap-2 flex-wrap">
                    {form.genres.map(g => <span key={g} className="px-2 py-1 bg-gray-700 rounded text-xs">{g}</span>)}
                    <span className="px-2 py-1 bg-purple-500/20 text-purple-400 rounded text-xs border border-purple-500/30">
                      {form.extended_metadata.subscription_rules.model.toUpperCase()}
                    </span>
                  </div>

                  <p className="text-gray-300 italic">"{form.tagline || form.extended_metadata.ai_attributes.ai_summary || form.overview}"</p>

                  <div className="mt-6 pt-6 border-t border-gray-800">
                    <p className="text-sm text-gray-400 flex gap-2 items-center">
                      <CheckCircle2 size={16} className="text-green-500" />
                      Ready to ingest into Supabase and Cloudflare R2 pipeline.
                    </p>
                  </div>
               </div>
            </div>
          )}
        </div>

        {/* Footer */}
        <div className="px-6 py-4 border-t border-gray-800 bg-gray-800/50 flex justify-between items-center">
          <button 
            onClick={prevStep}
            disabled={step === 1}
            className="px-5 py-2 rounded-lg font-medium text-gray-300 hover:text-white hover:bg-gray-700 disabled:opacity-50 disabled:cursor-not-allowed transition-colors"
          >
            Back
          </button>
          
          {step < steps.length ? (
            <button 
              onClick={nextStep}
              className="px-6 py-2 bg-blue-600 hover:bg-blue-500 text-white rounded-lg font-medium flex items-center gap-2 transition-colors shadow-lg shadow-blue-500/20"
            >
              Continue <ChevronRight size={18} />
            </button>
          ) : (
            <button 
              onClick={handleSubmit}
              disabled={loading}
              className="px-6 py-2 bg-green-600 hover:bg-green-500 text-white rounded-lg font-medium flex items-center gap-2 transition-colors shadow-lg shadow-green-500/20"
            >
              {loading ? <Loader2 size={18} className="animate-spin" /> : <Upload size={18} />}
              {loading ? 'Publishing...' : 'Publish to Catalog'}
            </button>
          )}
        </div>
      </div>
    </div>
  )
}
