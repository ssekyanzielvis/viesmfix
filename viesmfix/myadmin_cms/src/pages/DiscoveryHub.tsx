import React, { useEffect, useState } from 'react'
import { api } from '@/lib/api'
import {
  Compass, Film, Tv, Eye, EyeOff, Bell, Calendar, CheckCircle2,
  Loader2, Filter, AlertTriangle, RefreshCw, Search
} from 'lucide-react'

const AVAILABILITY_LABELS: Record<string, { label: string; color: string }> = {
  published_playable: { label: 'Playable', color: 'bg-emerald-100 text-emerald-700 dark:bg-emerald-950 dark:text-emerald-300' },
  available: { label: 'Fully Available', color: 'bg-emerald-100 text-emerald-700 dark:bg-emerald-950 dark:text-emerald-300' },
  partially_available: { label: 'Partially Available', color: 'bg-blue-100 text-blue-700 dark:bg-blue-950 dark:text-blue-300' },
  metadata_only: { label: 'Metadata Only', color: 'bg-amber-100 text-amber-700 dark:bg-amber-950 dark:text-amber-300' },
  awaiting_upload: { label: 'Awaiting Upload', color: 'bg-zinc-100 text-zinc-700 dark:bg-surface-800 dark:text-zinc-300' },
  uploading: { label: 'Uploading', color: 'bg-indigo-100 text-indigo-700' },
  processing: { label: 'Processing', color: 'bg-purple-100 text-purple-700' },
  ready_for_publication: { label: 'Ready to Publish', color: 'bg-teal-100 text-teal-700' },
  archived: { label: 'Archived', color: 'bg-zinc-200 text-zinc-600' },
}

export default function DiscoveryHub() {
  const [items, setItems] = useState<any[]>([])
  const [loading, setLoading] = useState(true)
  const [mediaFilter, setMediaFilter] = useState('all')
  const [availFilter, setAvailFilter] = useState('all')
  const [pubFilter, setPubFilter] = useState('all')
  const [searchQuery, setSearchQuery] = useState('')
  const [statusMsg, setStatusMsg] = useState<string | null>(null)
  const [errorMsg, setErrorMsg] = useState<string | null>(null)

  const loadCatalog = async () => {
    setLoading(true)
    setErrorMsg(null)
    try {
      const res = await api.get('/discovery/admin/catalog', {
        params: {
          media_type: mediaFilter,
          availability: availFilter,
          publication_status: pubFilter,
        },
      })
      setItems(res.data?.items || [])
    } catch {
      setErrorMsg('Failed to load unified discovery catalog')
    } finally {
      setLoading(false)
    }
  }

  useEffect(() => {
    loadCatalog()
  }, [mediaFilter, availFilter, pubFilter])

  const filteredItems = searchQuery.trim()
    ? items.filter((item) =>
        String(item.title || '').toLowerCase().includes(searchQuery.trim().toLowerCase())
      )
    : items

  const updatePublication = async (item: any, patch: Record<string, any>) => {
    try {
      await api.patch('/discovery/admin/publication', {
        media_type: item.media_type,
        content_id: item.id,
        ...patch,
      })
      setStatusMsg(`Updated publication controls for "${item.title}"`)
      await loadCatalog()
    } catch {
      setErrorMsg('Failed to update publication settings')
    }
  }

  return (
    <div className="space-y-6">
      <div className="flex flex-wrap items-center justify-between gap-4">
        <div>
          <h1 className="text-2xl font-bold text-zinc-900 dark:text-white flex items-center gap-2">
            <Compass size={24} className="text-blue-500" /> Unified Discovery & Availability Hub
          </h1>
          <p className="text-sm text-zinc-500 dark:text-zinc-400">
            Manage metadata visibility, Coming Soon flags, Notify Me permissions, and playback availability across Movies and TV Series.
          </p>
        </div>
        <button
          onClick={loadCatalog}
          disabled={loading}
          className="px-3.5 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 bg-white dark:bg-surface-900 text-xs font-semibold text-zinc-700 dark:text-zinc-200 hover:bg-zinc-50 dark:hover:bg-surface-800 inline-flex items-center gap-1.5"
        >
          <RefreshCw size={14} className={loading ? 'animate-spin' : ''} /> Refresh Catalog
        </button>
      </div>

      {statusMsg && (
        <div className="p-3 rounded-xl bg-emerald-50 dark:bg-emerald-950/40 border border-emerald-200 dark:border-emerald-900 text-emerald-700 dark:text-emerald-300 text-sm flex items-center gap-2">
          <CheckCircle2 size={15} /> {statusMsg}
        </div>
      )}
      {errorMsg && (
        <div className="p-3 rounded-xl bg-red-50 dark:bg-red-950/40 border border-red-200 dark:border-red-900 text-red-700 dark:text-red-300 text-sm flex items-center gap-2">
          <AlertTriangle size={15} /> {errorMsg}
        </div>
      )}

      {/* Filters */}
      <div className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-2xl p-4 flex flex-wrap items-center gap-3">
        <Filter size={15} className="text-zinc-400" />
        <select
          value={mediaFilter}
          onChange={(e) => setMediaFilter(e.target.value)}
          className="px-3 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 bg-white dark:bg-surface-900 text-xs font-medium"
        >
          <option value="all">All Content (Movies & TV)</option>
          <option value="movie">Movies Only</option>
          <option value="tv">TV Series Only</option>
        </select>
        <select
          value={availFilter}
          onChange={(e) => setAvailFilter(e.target.value)}
          className="px-3 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 bg-white dark:bg-surface-900 text-xs font-medium"
        >
          <option value="all">All Availability States</option>
          <option value="metadata_only">Metadata Only</option>
          <option value="partially_available">Partially Available</option>
          <option value="published_playable">Playable (Movies)</option>
          <option value="available">Fully Available (Series)</option>
          <option value="awaiting_upload">Awaiting Upload</option>
          <option value="uploading">Uploading</option>
          <option value="processing">Processing</option>
        </select>
        <select
          value={pubFilter}
          onChange={(e) => setPubFilter(e.target.value)}
          className="px-3 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 bg-white dark:bg-surface-900 text-xs font-medium"
        >
          <option value="all">All Publication States</option>
          <option value="Published">Published</option>
          <option value="Draft">Draft</option>
          <option value="Archived">Archived</option>
        </select>
        <div className="relative flex-1 min-w-[200px]">
          <Search size={14} className="absolute left-3 top-1/2 -translate-y-1/2 text-zinc-400" />
          <input
            type="text"
            value={searchQuery}
            onChange={(e) => setSearchQuery(e.target.value)}
            placeholder="Filter by title..."
            className="w-full pl-8 pr-3 py-2 rounded-xl border border-zinc-200 dark:border-surface-700 bg-white dark:bg-surface-900 text-xs font-medium"
          />
        </div>
        <span className="text-xs text-zinc-500 dark:text-zinc-400 font-medium ml-auto">
          Showing {filteredItems.length} item{filteredItems.length === 1 ? '' : 's'}
        </span>
      </div>

      {/* Unified Table */}
      <div className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-2xl overflow-hidden">
        {loading ? (
          <div className="py-16 text-center"><Loader2 className="animate-spin mx-auto text-blue-500" /></div>
        ) : filteredItems.length === 0 ? (
          <div className="py-16 text-center text-sm text-zinc-500">No items match the current filters.</div>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-xs">
              <thead className="bg-zinc-50 dark:bg-surface-950 border-b border-zinc-200 dark:border-surface-800 text-zinc-500">
                <tr>
                  <th className="text-left p-3">Content</th>
                  <th className="text-left p-3">Type</th>
                  <th className="text-left p-3">Playback Availability</th>
                  <th className="text-left p-3">Metadata Publication</th>
                  <th className="text-left p-3">Coming Soon</th>
                  <th className="text-left p-3">Notify Me</th>
                </tr>
              </thead>
              <tbody>
                {filteredItems.map((item) => {
                  const badge = AVAILABILITY_LABELS[item.availability_state] || AVAILABILITY_LABELS.metadata_only
                  return (
                    <tr key={`${item.media_type}-${item.id}`} className="border-b last:border-none border-zinc-100 dark:border-surface-800/60">
                      <td className="p-3 font-semibold text-zinc-900 dark:text-white flex items-center gap-2.5">
                        {item.poster_url ? (
                          <img src={item.poster_url} alt={item.title} className="w-8 h-11 object-cover rounded" />
                        ) : (
                          <div className="w-8 h-11 rounded bg-zinc-200 dark:bg-surface-800" />
                        )}
                        <div>
                          <div>{item.title}</div>
                          {item.availability_label && (
                            <div className="text-[10px] font-normal text-zinc-500">{item.availability_label}</div>
                          )}
                        </div>
                      </td>
                      <td className="p-3">
                        <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded bg-zinc-100 dark:bg-surface-800">
                          {item.media_type === 'tv' ? <Tv size={12} /> : <Film size={12} />}
                          {item.media_type === 'tv' ? 'TV Series' : 'Movie'}
                        </span>
                      </td>
                      <td className="p-3">
                        <span className={`px-2 py-0.5 rounded-full font-medium ${badge.color}`}>
                          {badge.label}
                        </span>
                      </td>
                      <td className="p-3">
                        <button
                          onClick={() => updatePublication(item, { is_published: !item.is_published })}
                          className={`px-2.5 py-1 rounded-lg font-semibold inline-flex items-center gap-1 ${
                            item.is_published
                              ? 'bg-emerald-100 text-emerald-700 dark:bg-emerald-950 dark:text-emerald-300'
                              : 'bg-zinc-100 text-zinc-700 dark:bg-surface-800 dark:text-zinc-300'
                          }`}
                        >
                          {item.is_published ? <Eye size={12} /> : <EyeOff size={12} />}
                          {item.is_published ? 'Published' : 'Draft'}
                        </button>
                      </td>
                      <td className="p-3">
                        <button
                          onClick={() => updatePublication(item, { show_in_coming_soon: !item.show_in_coming_soon })}
                          className={`px-2.5 py-1 rounded-lg inline-flex items-center gap-1 ${
                            item.show_in_coming_soon ? 'bg-amber-100 text-amber-700' : 'bg-zinc-100 dark:bg-surface-800 text-zinc-500'
                          }`}
                        >
                          <Calendar size={12} /> {item.show_in_coming_soon ? 'Yes' : 'No'}
                        </button>
                      </td>
                      <td className="p-3">
                        <button
                          onClick={() => updatePublication(item, { allow_notifications: !item.allow_notifications })}
                          className={`px-2.5 py-1 rounded-lg inline-flex items-center gap-1 ${
                            item.allow_notifications ? 'bg-blue-100 text-blue-700' : 'bg-zinc-100 dark:bg-surface-800 text-zinc-500'
                          }`}
                        >
                          <Bell size={12} /> {item.allow_notifications ? 'Enabled' : 'Disabled'}
                        </button>
                      </td>
                    </tr>
                  )
                })}
              </tbody>
            </table>
          </div>
        )}
      </div>
    </div>
  )
}
