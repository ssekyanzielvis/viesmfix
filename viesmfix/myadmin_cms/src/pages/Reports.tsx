import { useCallback, useEffect, useMemo, useState } from 'react'
import { ClipboardList, Download, RefreshCw, Loader2 } from 'lucide-react'
import { api } from '../lib/api'

interface Row {
  movie_id: number; title: string; favorites: number; watchlist_adds: number
  comments: number; ratings_count: number; avg_rating: number | null; playback_starts: number
}
type SortKey = 'favorites' | 'watchlist_adds' | 'playback_starts' | 'comments' | 'conversion'

// Save-to-view: share of watchlisted titles that also have playback progress (null when nothing saved).
const conversion = (r: Row) => (r.watchlist_adds > 0 ? Math.min(100, (r.playback_starts / r.watchlist_adds) * 100) : null)

export default function Reports() {
  const [rows, setRows] = useState<Row[]>([])
  const [needsSync, setNeedsSync] = useState(false)
  const [loading, setLoading] = useState(true)
  const [sort, setSort] = useState<SortKey>('favorites')

  const load = useCallback(async (silent = false) => {
    if (!silent) setLoading(true)
    try {
      const { data } = await api.get<{ available: boolean; items: Row[] }>(
        '/admin/analytics/content-performance', { params: { limit: 100 } })
      setRows(data.items ?? [])
      setNeedsSync(!data.available)
    } catch {
      setNeedsSync(true)
    } finally {
      if (!silent) setLoading(false)
    }
  }, [])

  useEffect(() => { load() }, [load])

  useEffect(() => {
    if (!needsSync) return
    const timer = window.setTimeout(() => {
      load(true)
    }, 3000)
    return () => window.clearTimeout(timer)
  }, [needsSync, load])

  const sorted = useMemo(() => [...rows].sort((a, b) =>
    sort === 'conversion' ? (conversion(b) ?? -1) - (conversion(a) ?? -1) : b[sort] - a[sort]), [rows, sort])

  const exportCsv = () => {
    const lines = ['Title,Favorites,Watchlist adds,Playback starts,Save-to-view %,Comments,Ratings,Avg rating',
      ...sorted.map(r => `"${r.title.replace(/"/g, '""')}",${r.favorites},${r.watchlist_adds},${r.playback_starts},${conversion(r)?.toFixed(1) ?? ''},${r.comments},${r.ratings_count},${r.avg_rating ?? ''}`)]
    const url = URL.createObjectURL(new Blob([lines.join('\n')], { type: 'text/csv' }))
    const a = document.createElement('a')
    a.href = url
    a.download = `content_engagement_${new Date().toISOString().split('T')[0]}.csv`
    a.click()
    URL.revokeObjectURL(url)
  }

  const th = (key: SortKey, label: string) => (
    <th onClick={() => setSort(key)} className={`cursor-pointer ${sort === key ? 'text-zinc-900 dark:text-white' : ''}`}>
      {label}{sort === key ? ' ▼' : ''}
    </th>
  )

  return (
    <div className="space-y-6 animate-in">
      <div className="flex items-center justify-between border-b border-zinc-200 dark:border-surface-800 pb-4">
        <div>
          <h2 className="text-2xl font-bold text-zinc-900 dark:text-white flex items-center gap-2">
            <ClipboardList size={24} /> Content Engagement Report
          </h2>
          <p className="text-sm text-zinc-500 dark:text-zinc-400 mt-1">
            Current totals from live data. Historical trends are not shown: only current saved states exist, and daily history starts once event tracking is deployed.
          </p>
        </div>
        <div className="flex gap-2">
          <button onClick={() => load()} disabled={loading} className="btn-secondary flex items-center gap-2 text-sm cursor-pointer">
            {loading ? <Loader2 size={16} className="animate-spin" /> : <RefreshCw size={16} />} Refresh
          </button>
          <button onClick={exportCsv} disabled={!rows.length} className="btn-primary flex items-center gap-2 text-sm disabled:opacity-50 cursor-pointer">
            <Download size={16} /> Export CSV
          </button>
        </div>
      </div>

      <div className="glass-card p-6 overflow-x-auto">
        <table className="data-table">
          <thead>
            <tr>
              <th>Title</th>
              {th('favorites', 'Favorites')}
              {th('watchlist_adds', 'Watchlist')}
              {th('playback_starts', 'Playback starts')}
              {th('conversion', 'Save-to-view')}
              {th('comments', 'Comments')}
              <th>Rating</th>
            </tr>
          </thead>
          <tbody>
            {!loading && sorted.length === 0 && (
              <tr><td colSpan={7} className="text-center text-zinc-500">No engagement data recorded yet.</td></tr>
            )}
            {sorted.map(r => {
              const c = conversion(r)
              return (
                <tr key={r.movie_id}>
                  <td className="font-semibold text-zinc-900 dark:text-white">{r.title}</td>
                  <td>{r.favorites}</td>
                  <td>{r.watchlist_adds}</td>
                  <td>{r.playback_starts}</td>
                  <td>{c != null ? `${c.toFixed(0)}%` : '—'}</td>
                  <td>{r.comments}</td>
                  <td>{r.avg_rating != null ? `${r.avg_rating} (${r.ratings_count})` : '—'}</td>
                </tr>
              )
            })}
          </tbody>
        </table>
      </div>
    </div>
  )
}
