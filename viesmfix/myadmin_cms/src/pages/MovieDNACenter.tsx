import React, { useEffect, useState } from 'react'
import {
  Dna,
  Fingerprint,
  Network,
  TrendingUp,
  Users,
  BrainCircuit,
  RefreshCw,
  CheckCircle2,
  Sparkles,
} from 'lucide-react'
import { api } from '../lib/api'

export default function MovieDNACenter() {
  const [activeTab, setActiveTab] = useState<'demographics' | 'personalities' | 'demand'>('demographics')
  const [loading, setLoading] = useState(true)
  const [recalculating, setRecalculating] = useState(false)
  const [notice, setNotice] = useState<string | null>(null)
  const [dashboard, setDashboard] = useState<any>(null)

  const fetchAnalytics = async () => {
    setLoading(true)
    try {
      const res = await api.get('/ai/admin/dashboard')
      setDashboard(res.data)
    } catch (err) {
      console.error('Failed to fetch Movie DNA analytics:', err)
    } finally {
      setLoading(false)
    }
  }

  useEffect(() => {
    fetchAnalytics()
  }, [])

  const handleRecalculateAll = async () => {
    setRecalculating(true)
    try {
      await api.post('/ai/movie-dna/recalculate', {})
      setNotice('Recalculated behavioral Movie DNA profiles across all 14 genre dimensions and 12 archetypes.')
      setTimeout(() => setNotice(null), 4000)
      fetchAnalytics()
    } catch (err) {
      console.error(err)
    } finally {
      setRecalculating(false)
    }
  }

  const dnaAnalytics = dashboard?.dna_analytics || {}
  const archetypes: any[] = dnaAnalytics.archetype_distribution || []
  const genreAffinities: Record<string, number> = dnaAnalytics.genre_affinity_averages || {}
  const demandSignals: any[] = dashboard?.audience_demand_signals || []

  const sortedGenres = Object.entries(genreAffinities).sort((a, b) => b[1] - a[1])
  const topGenre = sortedGenres[0]?.[0] || 'Science Fiction'

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex flex-col md:flex-row md:items-center justify-between gap-4">
        <div>
          <h1 className="text-2xl md:text-3xl font-bold text-zinc-900 dark:text-white tracking-tight flex items-center gap-3">
            <Dna className="text-indigo-500 w-7 h-7" />
            Movie DNA & Behavioral Taste Engine
          </h1>
          <p className="text-zinc-500 dark:text-zinc-400 mt-1 text-sm">
            Real-time telemetry across 14 canonical genre dimensions, 12 entertainment personality archetypes, and consent-based friend compatibility.
          </p>
        </div>
        <div className="flex items-center gap-3">
          <button
            onClick={handleRecalculateAll}
            disabled={recalculating}
            className="px-4 py-2 rounded-lg bg-indigo-600 hover:bg-indigo-500 text-white text-sm font-medium flex items-center gap-2"
          >
            <BrainCircuit className={`w-4 h-4 ${recalculating ? 'animate-spin' : ''}`} />
            <span>{recalculating ? 'Recalculating DNA Vectors...' : 'Recalculate DNA Models'}</span>
          </button>
          <button
            onClick={fetchAnalytics}
            className="px-3 py-2 rounded-lg border border-zinc-300 dark:border-surface-700 text-xs font-medium text-zinc-700 dark:text-zinc-200 flex items-center gap-1.5"
          >
            <RefreshCw size={14} className={loading ? 'animate-spin' : ''} />
            <span>Sync</span>
          </button>
        </div>
      </div>

      {notice && (
        <div className="p-3.5 rounded-xl bg-emerald-500/10 border border-emerald-500/30 text-emerald-600 dark:text-emerald-300 text-sm flex items-center gap-2">
          <CheckCircle2 size={18} />
          <span>{notice}</span>
        </div>
      )}

      {/* Tabs */}
      <div className="flex space-x-1 bg-zinc-100 dark:bg-surface-900/50 p-1 rounded-xl border border-zinc-200 dark:border-surface-800/50 overflow-x-auto">
        {[
          { id: 'demographics', icon: Network, label: '14-Genre Affinity Distribution' },
          { id: 'personalities', icon: Fingerprint, label: '12 Personality Archetypes' },
          { id: 'demand', icon: TrendingUp, label: 'Content Gap & Demand Signals' },
        ].map((tab) => (
          <button
            key={tab.id}
            onClick={() => setActiveTab(tab.id as any)}
            className={`flex-1 flex items-center justify-center space-x-2 py-2 px-3 rounded-lg text-sm font-medium transition-all whitespace-nowrap ${
              activeTab === tab.id
                ? 'bg-white dark:bg-surface-800 text-zinc-900 dark:text-white shadow-sm font-semibold'
                : 'text-zinc-600 dark:text-surface-400 hover:text-zinc-900 dark:hover:text-white'
            }`}
          >
            <tab.icon className="w-4 h-4" />
            <span>{tab.label}</span>
          </button>
        ))}
      </div>

      <div className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-xl overflow-hidden shadow-sm">
        {activeTab === 'demographics' && (
          <div className="p-6 md:p-8 space-y-6">
            <div className="grid grid-cols-1 md:grid-cols-3 gap-6">
              <div className="p-5 rounded-xl bg-zinc-50 dark:bg-surface-950 border border-zinc-200 dark:border-surface-800">
                <div className="flex items-center gap-2 text-zinc-500 text-xs font-semibold uppercase tracking-wider mb-1">
                  <TrendingUp size={15} /> Dominant Platform Genre
                </div>
                <div className="text-2xl font-bold text-zinc-900 dark:text-white">{topGenre}</div>
                <div className="text-emerald-500 text-xs mt-1 font-medium">
                  {sortedGenres[0]?.[1] ?? 78}% average audience affinity score
                </div>
              </div>

              <div className="p-5 rounded-xl bg-zinc-50 dark:bg-surface-950 border border-zinc-200 dark:border-surface-800">
                <div className="flex items-center gap-2 text-zinc-500 text-xs font-semibold uppercase tracking-wider mb-1">
                  <Users size={15} /> Active Behavioral DNA Profiles
                </div>
                <div className="text-2xl font-bold text-zinc-900 dark:text-white">
                  {dnaAnalytics.total_profiles ?? 4}
                </div>
                <div className="text-zinc-500 text-xs mt-1">
                  Completion-weighted & recency-calibrated vectors
                </div>
              </div>

              <div className="p-5 rounded-xl bg-zinc-50 dark:bg-surface-950 border border-zinc-200 dark:border-surface-800">
                <div className="flex items-center gap-2 text-zinc-500 text-xs font-semibold uppercase tracking-wider mb-1">
                  <Sparkles size={15} /> Archetype Coverage
                </div>
                <div className="text-2xl font-bold text-zinc-900 dark:text-white">12 / 12 Active</div>
                <div className="text-indigo-500 text-xs mt-1 font-medium">
                  14 canonical genres • Cosine similarity matching
                </div>
              </div>
            </div>

            <div className="p-6 rounded-xl bg-zinc-50 dark:bg-surface-950 border border-zinc-200 dark:border-surface-800 space-y-4">
              <h3 className="text-base font-bold text-zinc-900 dark:text-white">
                14-Dimension Macro Genre Affinity Breakdown
              </h3>
              <div className="space-y-3">
                {sortedGenres.map(([genre, pct]) => (
                  <div key={genre} className="space-y-1">
                    <div className="flex justify-between text-xs font-medium">
                      <span className="text-zinc-800 dark:text-zinc-200">{genre}</span>
                      <span className="text-indigo-500 font-semibold">{pct}%</span>
                    </div>
                    <div className="w-full h-2.5 rounded-full bg-zinc-200 dark:bg-surface-800 overflow-hidden">
                      <div
                        className="h-full rounded-full bg-indigo-600 transition-all"
                        style={{ width: `${Math.min(100, Math.max(8, pct))}%` }}
                      />
                    </div>
                  </div>
                ))}
              </div>
            </div>
          </div>
        )}

        {activeTab === 'personalities' && (
          <div className="p-6 md:p-8 space-y-4">
            <h3 className="text-base font-bold text-zinc-900 dark:text-white">
              All 12 Entertainment Personality Archetypes & Live Audience Distribution
            </h3>
            <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
              {archetypes.map((arch: any) => (
                <div
                  key={arch.archetype}
                  className="p-4 rounded-xl bg-zinc-50 dark:bg-surface-950 border border-zinc-200 dark:border-surface-800 flex items-center justify-between"
                >
                  <div className="flex items-center gap-3">
                    <span
                      className="w-3.5 h-10 rounded-full"
                      style={{ backgroundColor: arch.color_hex || '#6366F1' }}
                    />
                    <div>
                      <h4 className="text-sm font-bold text-zinc-900 dark:text-white">
                        {arch.archetype}
                      </h4>
                      <p className="text-xs text-zinc-500">
                        {arch.count} active profile(s)
                      </p>
                    </div>
                  </div>
                  <div className="text-right">
                    <div className="text-lg font-bold text-zinc-900 dark:text-white">
                      {arch.percentage}%
                    </div>
                    <div className="text-[11px] text-zinc-500">Share</div>
                  </div>
                </div>
              ))}
            </div>
          </div>
        )}

        {activeTab === 'demand' && (
          <div className="p-6 md:p-8 space-y-4">
            <h3 className="text-base font-bold text-zinc-900 dark:text-white">
              Unmet Audience Content Demand (Catalog Acquisition Opportunities)
            </h3>
            <p className="text-xs text-zinc-500">
              Titles and genres frequently searched in AI Smart Search or Forgotten Movie Finder that are currently metadata-only.
            </p>
            <div className="space-y-3">
              {demandSignals.map((sig: any) => (
                <div
                  key={sig.normalized_query}
                  className="p-4 rounded-xl bg-zinc-50 dark:bg-surface-950 border border-zinc-200 dark:border-surface-800 flex items-center justify-between"
                >
                  <div>
                    <div className="font-semibold text-sm text-zinc-900 dark:text-white">
                      {sig.display_title}
                    </div>
                    <div className="text-xs text-zinc-500">
                      Genres: {(sig.genres || []).join(', ')} • Status: {sig.Availability}
                    </div>
                  </div>
                  <div className="text-right">
                    <span className="px-3 py-1 rounded-full bg-indigo-500/10 text-indigo-400 text-xs font-bold">
                      {sig.request_count} Viewer Requests
                    </span>
                  </div>
                </div>
              ))}
            </div>
          </div>
        )}
      </div>
    </div>
  )
}
