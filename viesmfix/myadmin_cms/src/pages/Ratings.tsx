import { useCallback, useEffect, useState } from 'react'
import { Star, TrendingUp, BarChart3, RefreshCw, Loader2 } from 'lucide-react'
import { api } from '../lib/api'

interface RatedMovie {
  movie_id: number
  title: string
  total_ratings: number
  avg_rating: number
}

interface RatingBucket {
  rating: number
  count: number
}

export default function Ratings() {
  const [topRated, setTopRated] = useState<RatedMovie[]>([])
  const [distribution, setDistribution] = useState<RatingBucket[]>([])
  const [needsSync, setNeedsSync] = useState(false)
  const [loading, setLoading] = useState(true)

  const load = useCallback(async (silent = false) => {
    if (!silent) setLoading(true)
    try {
      const { data } = await api.get<{
        available: boolean
        top_rated: RatedMovie[]
        distribution: RatingBucket[]
      }>('/admin/analytics/ratings')
      setTopRated(data.top_rated ?? [])
      setDistribution(data.distribution ?? [])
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

  const totalCount = distribution.reduce((sum, b) => sum + Number(b.count), 0)
  const countFor = (star: number) =>
    Number(distribution.find(d => Number(d.rating) === star)?.count ?? 0)

  return (
    <div className="space-y-6 animate-in">
      <div className="flex items-center justify-between border-b border-surface-800 pb-4">
        <div>
          <h2 className="text-2xl font-bold text-white flex items-center gap-2">
            <Star className="text-brand-400" /> Ratings & Reviews
          </h2>
          <p className="text-sm text-surface-400 mt-1">
            Live star ratings submitted by viewers ({totalCount.toLocaleString()} total).
          </p>
        </div>
        <button onClick={() => load()} disabled={loading} className="btn-secondary flex items-center gap-2 text-sm">
          {loading ? <Loader2 size={14} className="animate-spin" /> : <RefreshCw size={14} />} Refresh
        </button>
      </div>

      <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
        <div className="card p-6">
          <h3 className="text-lg font-semibold text-white mb-4 flex items-center gap-2">
            <TrendingUp size={18} className="text-emerald-400" /> Highest Rated Content
          </h3>
          {!loading && topRated.length === 0 && (
            <p className="text-sm text-surface-400">No ratings submitted yet.</p>
          )}
          <div className="space-y-3">
            {topRated.map((item, i) => (
              <div
                key={item.movie_id}
                className="flex items-center justify-between p-3 rounded-lg bg-surface-900/50 border border-surface-800"
              >
                <div className="flex items-center gap-3">
                  <span className="text-lg font-bold text-surface-500 w-6">{i + 1}</span>
                  <div>
                    <p className="font-medium text-white">{item.title}</p>
                    <p className="text-xs text-surface-400">
                      {Number(item.total_ratings).toLocaleString()} rating{Number(item.total_ratings) === 1 ? '' : 's'}
                    </p>
                  </div>
                </div>
                <div className="flex items-center gap-1 bg-amber-500/10 px-3 py-1 rounded-full border border-amber-500/20">
                  <Star size={14} className="text-amber-400 fill-amber-400" />
                  <span className="font-bold text-amber-400">{Number(item.avg_rating).toFixed(2)}</span>
                </div>
              </div>
            ))}
          </div>
        </div>

        <div className="card p-6">
          <h3 className="text-lg font-semibold text-white mb-4 flex items-center gap-2">
            <BarChart3 size={18} className="text-brand-400" /> Star Distribution (1–5)
          </h3>
          <div className="space-y-3">
            {[5, 4, 3, 2, 1].map(star => {
              const count = countFor(star)
              const pct = totalCount > 0 ? Math.round((count / totalCount) * 100) : 0
              return (
                <div key={star} className="space-y-1">
                  <div className="flex justify-between text-xs text-surface-300">
                    <span>{star} ★</span>
                    <span>{count.toLocaleString()} ({pct}%)</span>
                  </div>
                  <div className="w-full h-2 rounded bg-surface-800 overflow-hidden">
                    <div className="h-full bg-amber-400" style={{ width: `${pct}%` }} />
                  </div>
                </div>
              )
            })}
          </div>
        </div>
      </div>
    </div>
  )
}
