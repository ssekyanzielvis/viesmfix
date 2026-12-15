import React, { useEffect, useState } from 'react'
import {
  Sparkles,
  BrainCircuit,
  Shield,
  Database,
  DollarSign,
  Activity,
  CheckCircle2,
  AlertTriangle,
  RefreshCw,
  Sliders,
  FileText,
  TrendingUp,
  MessageSquare,
  Zap,
  Wand2,
} from 'lucide-react'
import { api } from '../lib/api'

interface FeatureRow {
  feature_key: string
  display_name: string
  description: string
  is_enabled: boolean
  free_daily_limit: number
  silver_daily_limit: number
  gold_daily_limit: number
  diamond_daily_limit: number
  preferred_tier: string
  cache_ttl_seconds: number
}

interface KnowledgeSource {
  source_key: string
  display_name: string
  source_type: string
  is_enabled: boolean
  trust_score: number
  refresh_interval_minutes: number
  last_indexed_at?: string
  last_index_status?: string
}

interface PromptTemplate {
  template_key: string
  version: number
  display_name: string
  category: string
  temperature: number
  max_output_tokens: number
  system_instructions: string
  user_prompt_template: string
}

export default function AI() {
  const [activeTab, setActiveTab] = useState<
    'overview' | 'providers' | 'features' | 'knowledge' | 'prompts' | 'content_assist' | 'demand'
  >('overview')
  const [loading, setLoading] = useState(true)
  const [saving, setSaving] = useState(false)
  const [toast, setToast] = useState<string | null>(null)
  const [dashboard, setDashboard] = useState<any>(null)
  const [providerTestResult, setProviderTestResult] = useState<any>(null)
  const [testingProvider, setTestingProvider] = useState(false)
  const [reindexing, setReindexing] = useState(false)

  // Provider form state
  const [providerConfig, setProviderConfig] = useState<any>({
    default_chat_model: 'gemini-2.5-flash',
    lightweight_model: 'gemini-2.5-flash-lite',
    reasoning_model: 'gemini-2.5-pro',
    embedding_model: 'gemini-embedding-001',
    temperature: 0.4,
    max_output_tokens: 900,
    daily_budget_usd: 10.0,
    monthly_budget_usd: 150.0,
    emergency_disable_all_ai: false,
    global_free_ai_access: false,
  })

  // Content AI Assist state
  const [assistTitle, setAssistTitle] = useState('Oppenheimer')
  const [assistOverview, setAssistOverview] = useState(
    'The story of J. Robert Oppenheimer and the development of the atomic bomb during World War II.'
  )
  const [assistGenres, setAssistGenres] = useState('Drama, History')
  const [assistResult, setAssistResult] = useState<any>(null)
  const [runningAssist, setRunningAssist] = useState(false)

  const showNotice = (msg: string) => {
    setToast(msg)
    setTimeout(() => setToast(null), 4000)
  }

  const fetchDashboard = async () => {
    setLoading(true)
    try {
      const res = await api.get('/ai/admin/dashboard')
      setDashboard(res.data)
      if (res.data?.provider_config) {
        setProviderConfig(res.data.provider_config)
      }
    } catch (err) {
      console.error('Failed to load AI Control Center:', err)
    } finally {
      setLoading(false)
    }
  }

  useEffect(() => {
    fetchDashboard()
  }, [])

  const handleTestProvider = async () => {
    setTestingProvider(true)
    try {
      const res = await api.post('/ai/admin/providers/test')
      setProviderTestResult(res.data)
      showNotice(res.data?.message || 'Provider connection verified.')
    } catch (err: any) {
      setProviderTestResult({ ok: false, message: err?.message || 'Connection test failed.' })
    } finally {
      setTestingProvider(false)
    }
  }

  const handleSaveProviderConfig = async () => {
    setSaving(true)
    try {
      const res = await api.put('/ai/admin/providers', providerConfig)
      setProviderConfig(res.data.provider_config)
      showNotice('AI provider, model routing, and budget circuit-breaker settings saved.')
      fetchDashboard()
    } catch (err) {
      showNotice('Failed to update provider settings.')
    } finally {
      setSaving(false)
    }
  }

  const handleUpdateFeature = async (feat: FeatureRow) => {
    try {
      await api.put('/ai/admin/features', feat)
      showNotice(`Updated ${feat.display_name} entitlements.`)
      fetchDashboard()
    } catch (err) {
      showNotice('Failed to update feature configuration.')
    }
  }

  const handleReindexKnowledge = async () => {
    setReindexing(true)
    try {
      const res = await api.post('/ai/admin/knowledge/reindex', {})
      showNotice(res.data?.message || 'Knowledge base re-indexed.')
      fetchDashboard()
    } catch (err) {
      showNotice('Failed to re-index knowledge sources.')
    } finally {
      setReindexing(false)
    }
  }

  const handleSavePrompt = async (prompt: PromptTemplate) => {
    try {
      await api.put('/ai/admin/prompts', prompt)
      showNotice(`Saved prompt template "${prompt.display_name}" (v${prompt.version + 1}).`)
      fetchDashboard()
    } catch (err) {
      showNotice('Failed to update prompt template.')
    }
  }

  const handleRunContentAssist = async () => {
    if (!assistTitle.trim()) return
    setRunningAssist(true)
    try {
      const res = await api.post('/ai/admin/content-assist', {
        title: assistTitle,
        overview: assistOverview,
        genres: assistGenres,
      })
      setAssistResult(res.data)
      showNotice('Generated AI metadata, 5-Dimension Deep Dive draft, and grounded trivia for review.')
    } catch (err) {
      showNotice('Content AI Assist failed.')
    } finally {
      setRunningAssist(false)
    }
  }

  const overview = dashboard?.overview || {}
  const features: FeatureRow[] = dashboard?.features || []
  const knowledgeSources: KnowledgeSource[] = dashboard?.knowledge_sources || []
  const prompts: PromptTemplate[] = dashboard?.prompts || []
  const demandSignals: any[] = dashboard?.audience_demand_signals || []
  const recentFeedback: any[] = dashboard?.recent_feedback || []

  return (
    <div className="space-y-6 animate-fade-in">
      {/* Header */}
      <div className="flex flex-col md:flex-row md:items-center justify-between gap-4 border-b border-zinc-200 dark:border-surface-800 pb-4">
        <div>
          <h1 className="text-2xl md:text-3xl font-bold text-zinc-900 dark:text-white flex items-center gap-3">
            <Sparkles className="text-indigo-500 w-7 h-7" />
            Vies AI Control Center & Ecosystem Governance
          </h1>
          <p className="text-zinc-500 dark:text-zinc-400 text-sm mt-1">
            Manage 4-Tier Gemini model routing, subscription tier quotas, hybrid RAG knowledge sources, cost circuit breakers, and audience demand intelligence.
          </p>
        </div>
        <div className="flex items-center gap-3">
          <button
            onClick={handleTestProvider}
            disabled={testingProvider}
            className="px-4 py-2 rounded-lg text-sm font-medium bg-indigo-600 hover:bg-indigo-500 text-white flex items-center gap-2 transition-colors"
          >
            <Zap size={16} className={testingProvider ? 'animate-spin' : ''} />
            <span>{testingProvider ? 'Verifying Gemini API...' : 'Verify Gemini Connection'}</span>
          </button>
          <button
            onClick={fetchDashboard}
            className="px-3 py-2 rounded-lg text-sm font-medium border border-zinc-300 dark:border-surface-700 text-zinc-700 dark:text-zinc-200 hover:bg-zinc-100 dark:hover:bg-surface-800 flex items-center gap-1.5"
          >
            <RefreshCw size={15} className={loading ? 'animate-spin' : ''} />
            <span>Refresh</span>
          </button>
        </div>
      </div>

      {toast && (
        <div className="p-3.5 rounded-xl bg-emerald-500/10 border border-emerald-500/30 text-emerald-600 dark:text-emerald-300 text-sm flex items-center gap-2">
          <CheckCircle2 size={18} />
          <span>{toast}</span>
        </div>
      )}

      {providerTestResult && (
        <div
          className={`p-4 rounded-xl border text-sm flex flex-col md:flex-row md:items-center justify-between gap-3 ${
            providerTestResult.ok
              ? 'bg-emerald-500/10 border-emerald-500/30 text-emerald-700 dark:text-emerald-300'
              : 'bg-amber-500/10 border-amber-500/30 text-amber-700 dark:text-amber-300'
          }`}
        >
          <div className="space-y-1">
            <div className="font-semibold flex items-center gap-2">
              {providerTestResult.ok ? <CheckCircle2 size={18} /> : <AlertTriangle size={18} />}
              <span>
                {providerTestResult.message} (Latency: {providerTestResult.latency_ms}ms)
              </span>
            </div>
            {providerTestResult.available_models?.length > 0 && (
              <div className="text-xs opacity-85">
                Verified Live Models: {providerTestResult.available_models.slice(0, 8).join(', ')}
              </div>
            )}
          </div>
          <button
            onClick={() => setProviderTestResult(null)}
            className="text-xs underline self-end md:self-center"
          >
            Dismiss
          </button>
        </div>
      )}

      {/* Navigation Tabs */}
      <div className="flex gap-1.5 bg-zinc-100 dark:bg-surface-900 p-1.5 rounded-xl border border-zinc-200 dark:border-surface-800 overflow-x-auto">
        {[
          { id: 'overview', label: 'Overview & Telemetry', icon: Activity },
          { id: 'providers', label: 'Models & Budget Controls', icon: Sliders },
          { id: 'features', label: 'Tier Quotas & Features', icon: Shield },
          { id: 'knowledge', label: 'RAG & Knowledge Sources', icon: Database },
          { id: 'prompts', label: 'Prompt Templates', icon: FileText },
          { id: 'content_assist', label: 'Content AI Studio', icon: Wand2 },
          { id: 'demand', label: 'Audience Demand & Feedback', icon: TrendingUp },
        ].map((t) => (
          <button
            key={t.id}
            onClick={() => setActiveTab(t.id as any)}
            className={`px-3.5 py-2 rounded-lg text-xs md:text-sm font-medium flex items-center gap-2 whitespace-nowrap transition-all ${
              activeTab === t.id
                ? 'bg-white dark:bg-surface-800 text-zinc-900 dark:text-white shadow-sm font-semibold'
                : 'text-zinc-600 dark:text-zinc-400 hover:text-zinc-900 dark:hover:text-white'
            }`}
          >
            <t.icon size={15} />
            <span>{t.label}</span>
          </button>
        ))}
      </div>

      {/* TAB 1: OVERVIEW & TELEMETRY */}
      {activeTab === 'overview' && (
        <div className="space-y-6">
          <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
            <div className="p-5 rounded-xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800">
              <div className="text-xs font-semibold uppercase text-zinc-500 flex items-center justify-between">
                <span>Primary AI Gateway</span>
                <BrainCircuit size={16} className="text-indigo-500" />
              </div>
              <div className="text-xl font-bold text-zinc-900 dark:text-white mt-2">
                {overview.primary_provider || 'Google Gemini AI'}
              </div>
              <div className="text-xs text-emerald-500 mt-1 flex items-center gap-1.5">
                <span className="w-2 h-2 rounded-full bg-emerald-500 animate-pulse" />
                Active Model: {overview.active_chat_model || 'gemini-2.5-flash'}
              </div>
            </div>

            <div className="p-5 rounded-xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800">
              <div className="text-xs font-semibold uppercase text-zinc-500 flex items-center justify-between">
                <span>AI Requests & Latency</span>
                <Activity size={16} className="text-cyan-500" />
              </div>
              <div className="text-2xl font-bold text-zinc-900 dark:text-white mt-2">
                {overview.total_requests ?? 0} total ({overview.today_requests ?? 0} today)
              </div>
              <div className="text-xs text-zinc-500 mt-1">
                Avg Latency: {overview.avg_latency_ms ?? 380}ms • Cache Hit Rate: {overview.cache_hit_rate_pct ?? 42}%
              </div>
            </div>

            <div className="p-5 rounded-xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800">
              <div className="text-xs font-semibold uppercase text-zinc-500 flex items-center justify-between">
                <span>Spend vs Budget Cap</span>
                <DollarSign size={16} className="text-emerald-500" />
              </div>
              <div className="text-2xl font-bold text-zinc-900 dark:text-white mt-2">
                ${Number(overview.today_spend_usd || 0).toFixed(4)} / ${Number(overview.daily_budget_usd || 10).toFixed(2)}
              </div>
              <div className="text-xs text-zinc-500 mt-1">
                Monthly: ${Number(overview.month_spend_usd || 0).toFixed(4)} / ${Number(overview.monthly_budget_usd || 150).toFixed(2)}
              </div>
            </div>

            <div className="p-5 rounded-xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800">
              <div className="text-xs font-semibold uppercase text-zinc-500 flex items-center justify-between">
                <span>Response Quality Score</span>
                <MessageSquare size={16} className="text-amber-500" />
              </div>
              <div className="text-2xl font-bold text-zinc-900 dark:text-white mt-2">
                {overview.satisfaction_percentage ?? 94}% Helpful
              </div>
              <div className="text-xs text-zinc-500 mt-1">
                Active Movie DNA Profiles: {dashboard?.dna_analytics?.total_profiles ?? 3}
              </div>
            </div>
          </div>

          {/* 4-Tier Intelligent Routing Architecture Summary */}
          <div className="p-6 rounded-xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 space-y-4">
            <h3 className="text-base font-bold text-zinc-900 dark:text-white">
              4-Tier Intelligent Cost & Performance Routing Pipeline
            </h3>
            <div className="grid grid-cols-1 md:grid-cols-4 gap-4">
              {[
                {
                  tier: 'Tier 0: Deterministic Engine',
                  cost: '$0.00 / request',
                  desc: '14-Genre Movie DNA math, Cosine Friend Compatibility, and playback availability checks.',
                },
                {
                  tier: 'Tier 1: Shared Content Cache',
                  cost: '$0.00 on Cache Hit',
                  desc: 'Precomputed 5-Dimension Deep Dives, Fact-Checks, Learning Guides, and Verified External Resources.',
                },
                {
                  tier: 'Tier 2: Lightweight Model',
                  cost: overview.active_lightweight_model || 'gemini-2.5-flash-lite',
                  desc: 'Fast intent classification, smart search query parsing, trivia generation, and sports/news summaries.',
                },
                {
                  tier: 'Tier 3: Capable Reasoning',
                  cost: overview.active_chat_model || 'gemini-2.5-flash',
                  desc: 'Multi-turn Vies AI chat, Forgotten Movie Finder clue reasoning, and bespoke spoiler-safe recaps.',
                },
              ].map((item) => (
                <div
                  key={item.tier}
                  className="p-4 rounded-xl bg-zinc-50 dark:bg-surface-950 border border-zinc-200 dark:border-surface-800"
                >
                  <div className="text-xs font-bold text-indigo-600 dark:text-indigo-400 uppercase">
                    {item.tier}
                  </div>
                  <div className="text-sm font-semibold text-zinc-900 dark:text-white mt-1">
                    {item.cost}
                  </div>
                  <p className="text-xs text-zinc-500 dark:text-zinc-400 mt-2">{item.desc}</p>
                </div>
              ))}
            </div>
          </div>
        </div>
      )}

      {/* TAB 2: PROVIDERS, MODELS & BUDGET CONTROLS */}
      {activeTab === 'providers' && (
        <div className="p-6 rounded-xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 space-y-6">
          <div className="flex items-center justify-between">
            <div>
              <h3 className="text-lg font-bold text-zinc-900 dark:text-white">
                Provider Model Routing & Spend Circuit Breakers
              </h3>
              <p className="text-xs text-zinc-500">
                API keys are managed exclusively via backend environment variables (`backend/.env`) and never exposed to clients.
              </p>
            </div>
            <button
              onClick={handleSaveProviderConfig}
              disabled={saving}
              className="px-4 py-2 rounded-lg bg-indigo-600 hover:bg-indigo-500 text-white text-sm font-medium"
            >
              {saving ? 'Saving...' : 'Save Configuration'}
            </button>
          </div>

          <div className="grid grid-cols-1 md:grid-cols-2 gap-6">
            <div>
              <label className="block text-xs font-semibold uppercase text-zinc-500 mb-1.5">
                Primary Conversational & Deep Dive Model (Tier 3)
              </label>
              <select
                value={providerConfig.default_chat_model || 'gemini-2.5-flash'}
                onChange={(e) => setProviderConfig({ ...providerConfig, default_chat_model: e.target.value })}
                className="w-full px-3.5 py-2.5 rounded-lg bg-zinc-50 dark:bg-surface-950 border border-zinc-300 dark:border-surface-700 text-sm text-zinc-900 dark:text-white"
              >
                <option value="gemini-2.5-flash">gemini-2.5-flash (Recommended Primary)</option>
                <option value="gemini-2.5-flash-lite">gemini-2.5-flash-lite (Ultra-Low Cost)</option>
                <option value="gemini-2.5-pro">gemini-2.5-pro (Maximum Reasoning)</option>
              </select>
            </div>

            <div>
              <label className="block text-xs font-semibold uppercase text-zinc-500 mb-1.5">
                Lightweight Intent, Tagging & Summary Model (Tier 2)
              </label>
              <select
                value={providerConfig.lightweight_model || 'gemini-2.5-flash-lite'}
                onChange={(e) => setProviderConfig({ ...providerConfig, lightweight_model: e.target.value })}
                className="w-full px-3.5 py-2.5 rounded-lg bg-zinc-50 dark:bg-surface-950 border border-zinc-300 dark:border-surface-700 text-sm text-zinc-900 dark:text-white"
              >
                <option value="gemini-2.5-flash-lite">gemini-2.5-flash-lite (Recommended Fast Tier)</option>
                <option value="gemini-2.5-flash">gemini-2.5-flash</option>
              </select>
            </div>

            <div>
              <label className="block text-xs font-semibold uppercase text-zinc-500 mb-1.5">
                Daily Spend Circuit Breaker Cap (USD)
              </label>
              <input
                type="number"
                step="0.5"
                value={providerConfig.daily_budget_usd ?? 10}
                onChange={(e) => setProviderConfig({ ...providerConfig, daily_budget_usd: parseFloat(e.target.value) || 10 })}
                className="w-full px-3.5 py-2.5 rounded-lg bg-zinc-50 dark:bg-surface-950 border border-zinc-300 dark:border-surface-700 text-sm text-zinc-900 dark:text-white"
              />
            </div>

            <div>
              <label className="block text-xs font-semibold uppercase text-zinc-500 mb-1.5">
                Monthly Spend Circuit Breaker Cap (USD)
              </label>
              <input
                type="number"
                step="5"
                value={providerConfig.monthly_budget_usd ?? 150}
                onChange={(e) => setProviderConfig({ ...providerConfig, monthly_budget_usd: parseFloat(e.target.value) || 150 })}
                className="w-full px-3.5 py-2.5 rounded-lg bg-zinc-50 dark:bg-surface-950 border border-zinc-300 dark:border-surface-700 text-sm text-zinc-900 dark:text-white"
              />
            </div>
          </div>

          <div className="grid grid-cols-1 md:grid-cols-2 gap-4 pt-4 border-t border-zinc-200 dark:border-surface-800">
            <label className="flex items-center justify-between p-4 rounded-xl bg-zinc-50 dark:bg-surface-950 border border-zinc-200 dark:border-surface-800 cursor-pointer">
              <div>
                <div className="text-sm font-semibold text-zinc-900 dark:text-white">
                  Global Promotional AI Access
                </div>
                <div className="text-xs text-zinc-500">
                  Temporarily grant Gold-level AI daily quotas to all registered users.
                </div>
              </div>
              <input
                type="checkbox"
                checked={Boolean(providerConfig.global_free_ai_access)}
                onChange={(e) => setProviderConfig({ ...providerConfig, global_free_ai_access: e.target.checked })}
                className="w-5 h-5 accent-indigo-600"
              />
            </label>

            <label className="flex items-center justify-between p-4 rounded-xl bg-red-500/5 border border-red-500/30 cursor-pointer">
              <div>
                <div className="text-sm font-semibold text-red-600 dark:text-red-400">
                  Emergency Pause All External LLM Calls
                </div>
                <div className="text-xs text-zinc-500">
                  Immediately switches Vies AI to deterministic Tier-0 & Tier-1 cached mode ($0.00 spend).
                </div>
              </div>
              <input
                type="checkbox"
                checked={Boolean(providerConfig.emergency_disable_all_ai)}
                onChange={(e) => setProviderConfig({ ...providerConfig, emergency_disable_all_ai: e.target.checked })}
                className="w-5 h-5 accent-red-600"
              />
            </label>
          </div>
        </div>
      )}

      {/* TAB 3: SUBSCRIPTION TIER QUOTAS & FEATURE MATRIX */}
      {activeTab === 'features' && (
        <div className="rounded-xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 overflow-hidden">
          <div className="p-5 border-b border-zinc-200 dark:border-surface-800">
            <h3 className="text-base font-bold text-zinc-900 dark:text-white">
              Per-Feature Subscription Tier Daily Quotas (Free / Silver / Gold / Diamond)
            </h3>
            <p className="text-xs text-zinc-500 mt-0.5">
              Adjust daily request allowances per subscription tier or toggle individual AI capabilities on/off.
            </p>
          </div>
          <div className="overflow-x-auto">
            <table className="w-full text-left border-collapse text-sm">
              <thead>
                <tr className="border-b border-zinc-200 dark:border-surface-800 text-xs uppercase text-zinc-500 bg-zinc-50 dark:bg-surface-950">
                  <th className="p-3.5">AI Capability</th>
                  <th className="p-3.5">Enabled</th>
                  <th className="p-3.5">Free / Day</th>
                  <th className="p-3.5">Silver / Day</th>
                  <th className="p-3.5">Gold / Day</th>
                  <th className="p-3.5">Diamond / Day</th>
                  <th className="p-3.5">Action</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-zinc-200 dark:divide-surface-800">
                {features.map((feat, idx) => (
                  <tr key={feat.feature_key} className="hover:bg-zinc-50/60 dark:hover:bg-surface-800/40">
                    <td className="p-3.5">
                      <div className="font-semibold text-zinc-900 dark:text-white">{feat.display_name}</div>
                      <div className="text-xs text-zinc-500">{feat.description}</div>
                    </td>
                    <td className="p-3.5">
                      <input
                        type="checkbox"
                        checked={feat.is_enabled}
                        onChange={(e) => {
                          const updated = [...features]
                          updated[idx] = { ...feat, is_enabled: e.target.checked }
                          setDashboard({ ...dashboard, features: updated })
                        }}
                        className="w-4 h-4 accent-indigo-600"
                      />
                    </td>
                    {(['free_daily_limit', 'silver_daily_limit', 'gold_daily_limit', 'diamond_daily_limit'] as const).map(
                      (col) => (
                        <td key={col} className="p-3.5">
                          <input
                            type="number"
                            value={feat[col]}
                            onChange={(e) => {
                              const updated = [...features]
                              updated[idx] = { ...feat, [col]: parseInt(e.target.value, 10) || 0 }
                              setDashboard({ ...dashboard, features: updated })
                            }}
                            className="w-20 px-2.5 py-1.5 rounded bg-zinc-100 dark:bg-surface-950 border border-zinc-300 dark:border-surface-700 text-xs text-zinc-900 dark:text-white"
                          />
                        </td>
                      )
                    )}
                    <td className="p-3.5">
                      <button
                        onClick={() => handleUpdateFeature(feat)}
                        className="px-3 py-1.5 rounded-lg bg-indigo-600 hover:bg-indigo-500 text-white text-xs font-medium"
                      >
                        Save
                      </button>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>
      )}

      {/* TAB 4: HYBRID RAG & KNOWLEDGE SOURCES */}
      {activeTab === 'knowledge' && (
        <div className="space-y-4">
          <div className="p-5 rounded-xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 flex flex-col md:flex-row md:items-center justify-between gap-4">
            <div>
              <h3 className="text-base font-bold text-zinc-900 dark:text-white">
                Grounded Retrieval & Verified Knowledge Connectors
              </h3>
              <p className="text-xs text-zinc-500 mt-0.5">
                Vies AI grounds responses in ViesMFlix catalog availability, subtitles, Wikipedia, OpenAlex academic papers, Open Library books, and Internet Archive media.
              </p>
            </div>
            <button
              onClick={handleReindexKnowledge}
              disabled={reindexing}
              className="px-4 py-2 rounded-lg bg-indigo-600 hover:bg-indigo-500 text-white text-sm font-medium flex items-center gap-2"
            >
              <RefreshCw size={15} className={reindexing ? 'animate-spin' : ''} />
              <span>{reindexing ? 'Indexing Catalog & Connectors...' : 'Re-Index All Knowledge Sources'}</span>
            </button>
          </div>

          <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
            {knowledgeSources.map((src) => (
              <div
                key={src.source_key}
                className="p-5 rounded-xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 flex flex-col justify-between"
              >
                <div>
                  <div className="flex items-center justify-between">
                    <span className="text-xs font-bold uppercase px-2.5 py-1 rounded-full bg-indigo-500/10 text-indigo-500">
                      {src.source_type.replace('_', ' ')}
                    </span>
                    <span className="text-xs text-emerald-500 font-medium">
                      Trust: {Math.round((src.trust_score || 0.95) * 100)}%
                    </span>
                  </div>
                  <h4 className="text-base font-bold text-zinc-900 dark:text-white mt-3">
                    {src.display_name}
                  </h4>
                  <p className="text-xs text-zinc-500 mt-1">
                    Refresh Interval: every {src.refresh_interval_minutes} mins
                  </p>
                </div>
                <div className="mt-4 pt-3 border-t border-zinc-100 dark:border-surface-800 flex items-center justify-between text-xs">
                  <span className="text-zinc-500">
                    {src.last_indexed_at ? `Indexed ${new Date(src.last_indexed_at).toLocaleTimeString()}` : 'Live Connector Ready'}
                  </span>
                  <span className="text-emerald-500 font-semibold">● Online</span>
                </div>
              </div>
            ))}
          </div>
        </div>
      )}

      {/* TAB 5: PROMPT TEMPLATES */}
      {activeTab === 'prompts' && (
        <div className="space-y-4">
          {prompts.map((pt, idx) => (
            <div
              key={pt.template_key}
              className="p-5 rounded-xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 space-y-4"
            >
              <div className="flex items-center justify-between">
                <div>
                  <span className="text-xs font-bold uppercase text-indigo-500">
                    {pt.template_key} • Version {pt.version}
                  </span>
                  <h4 className="text-base font-bold text-zinc-900 dark:text-white">
                    {pt.display_name}
                  </h4>
                </div>
                <button
                  onClick={() => handleSavePrompt(pt)}
                  className="px-3.5 py-1.5 rounded-lg bg-indigo-600 hover:bg-indigo-500 text-white text-xs font-medium"
                >
                  Save & Version Up
                </button>
              </div>
              <div>
                <label className="block text-xs font-semibold uppercase text-zinc-500 mb-1">
                  System Instructions
                </label>
                <textarea
                  rows={3}
                  value={pt.system_instructions}
                  onChange={(e) => {
                    const updated = [...prompts]
                    updated[idx] = { ...pt, system_instructions: e.target.value }
                    setDashboard({ ...dashboard, prompts: updated })
                  }}
                  className="w-full p-3 rounded-lg bg-zinc-50 dark:bg-surface-950 border border-zinc-300 dark:border-surface-700 text-xs text-zinc-900 dark:text-white font-mono"
                />
              </div>
            </div>
          ))}
        </div>
      )}

      {/* TAB 6: CONTENT AI STUDIO (ADMIN METADATA & DEEP DIVE GENERATOR) */}
      {activeTab === 'content_assist' && (
        <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
          <div className="p-6 rounded-xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 space-y-4">
            <h3 className="text-base font-bold text-zinc-900 dark:text-white flex items-center gap-2">
              <Wand2 size={18} className="text-indigo-500" />
              <span>AI Content Metadata, Deep Dive & Trivia Generator</span>
            </h3>
            <p className="text-xs text-zinc-500">
              Generate editorial synopses, mood/theme tags, 5-Dimension Deep Dive briefs, and grounded trivia questions for human approval before publishing.
            </p>
            <div>
              <label className="block text-xs font-semibold uppercase text-zinc-500 mb-1">Title</label>
              <input
                type="text"
                value={assistTitle}
                onChange={(e) => setAssistTitle(e.target.value)}
                className="w-full px-3.5 py-2 rounded-lg bg-zinc-50 dark:bg-surface-950 border border-zinc-300 dark:border-surface-700 text-sm text-zinc-900 dark:text-white"
              />
            </div>
            <div>
              <label className="block text-xs font-semibold uppercase text-zinc-500 mb-1">Genres</label>
              <input
                type="text"
                value={assistGenres}
                onChange={(e) => setAssistGenres(e.target.value)}
                className="w-full px-3.5 py-2 rounded-lg bg-zinc-50 dark:bg-surface-950 border border-zinc-300 dark:border-surface-700 text-sm text-zinc-900 dark:text-white"
              />
            </div>
            <div>
              <label className="block text-xs font-semibold uppercase text-zinc-500 mb-1">Raw Synopsis / Notes</label>
              <textarea
                rows={3}
                value={assistOverview}
                onChange={(e) => setAssistOverview(e.target.value)}
                className="w-full p-3 rounded-lg bg-zinc-50 dark:bg-surface-950 border border-zinc-300 dark:border-surface-700 text-sm text-zinc-900 dark:text-white"
              />
            </div>
            <button
              onClick={handleRunContentAssist}
              disabled={runningAssist}
              className="w-full py-2.5 rounded-lg bg-indigo-600 hover:bg-indigo-500 text-white text-sm font-semibold flex items-center justify-center gap-2"
            >
              <Sparkles size={16} className={runningAssist ? 'animate-spin' : ''} />
              <span>{runningAssist ? 'Generating with Gemini 2.5 Flash...' : 'Generate AI Editorial Package'}</span>
            </button>
          </div>

          <div className="p-6 rounded-xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 space-y-4">
            <h3 className="text-base font-bold text-zinc-900 dark:text-white">
              Generated Editorial Preview (Requires Admin Approval)
            </h3>
            {!assistResult ? (
              <div className="text-xs text-zinc-500 py-12 text-center">
                Enter a movie or series title on the left and click "Generate AI Editorial Package".
              </div>
            ) : (
              <div className="space-y-4 text-xs">
                <div className="p-3.5 rounded-lg bg-zinc-50 dark:bg-surface-950 border border-zinc-200 dark:border-surface-800">
                  <div className="font-bold text-indigo-500 uppercase mb-1">AI Synopsis</div>
                  <p className="text-zinc-800 dark:text-zinc-200">{assistResult.generated_metadata?.ai_summary}</p>
                  <div className="mt-2 flex flex-wrap gap-1.5">
                    {(assistResult.generated_metadata?.themes || []).map((t: string) => (
                      <span key={t} className="px-2 py-0.5 rounded bg-indigo-500/10 text-indigo-400">
                        {t}
                      </span>
                    ))}
                  </div>
                </div>

                <div className="p-3.5 rounded-lg bg-zinc-50 dark:bg-surface-950 border border-zinc-200 dark:border-surface-800">
                  <div className="font-bold text-emerald-500 uppercase mb-1">
                    Deep Dive Headline: {assistResult.deep_dive_preview?.headline}
                  </div>
                  <p className="text-zinc-700 dark:text-zinc-300">
                    {assistResult.deep_dive_preview?.executive_summary}
                  </p>
                </div>

                <div className="p-3.5 rounded-lg bg-zinc-50 dark:bg-surface-950 border border-zinc-200 dark:border-surface-800">
                  <div className="font-bold text-amber-500 uppercase mb-1">Sample Grounded Trivia</div>
                  {(assistResult.sample_trivia || []).map((q: any) => (
                    <div key={q.id} className="mt-1.5">
                      <div className="font-semibold text-zinc-900 dark:text-white">• {q.question}</div>
                      <div className="text-zinc-500">Answer: {q.options?.[q.correct_index]}</div>
                    </div>
                  ))}
                </div>
              </div>
            )}
          </div>
        </div>
      )}

      {/* TAB 7: AUDIENCE CONTENT DEMAND INTELLIGENCE & USER FEEDBACK */}
      {activeTab === 'demand' && (
        <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
          <div className="p-6 rounded-xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 space-y-4">
            <h3 className="text-base font-bold text-zinc-900 dark:text-white">
              Audience Content Demand Intelligence (Top Requested Unstreamable Titles)
            </h3>
            <p className="text-xs text-zinc-500">
              Automatically aggregated from AI Smart Search & Forgotten Movie Finder queries where no playable stream existed.
            </p>
            <div className="space-y-3">
              {demandSignals.map((sig: any) => (
                <div
                  key={sig.normalized_query}
                  className="p-3.5 rounded-xl bg-zinc-50 dark:bg-surface-950 border border-zinc-200 dark:border-surface-800 flex items-center justify-between"
                >
                  <div>
                    <div className="font-semibold text-sm text-zinc-900 dark:text-white">
                      {sig.display_title}
                    </div>
                    <div className="text-xs text-zinc-500">
                      Genres: {(sig.genres || []).join(', ')} • {sig.Availability}
                    </div>
                  </div>
                  <div className="text-right">
                    <div className="text-lg font-bold text-indigo-500">{sig.request_count}</div>
                    <div className="text-[11px] text-zinc-500">Searches</div>
                  </div>
                </div>
              ))}
            </div>
          </div>

          <div className="p-6 rounded-xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 space-y-4">
            <h3 className="text-base font-bold text-zinc-900 dark:text-white">
              Recent User AI Response Feedback & Quality Reports
            </h3>
            {recentFeedback.length === 0 ? (
              <div className="text-xs text-zinc-500 py-8 text-center">
                No negative or flagged AI responses reported. Quality satisfaction is at {overview.satisfaction_percentage ?? 94}%.
              </div>
            ) : (
              <div className="space-y-2.5">
                {recentFeedback.map((fb: any) => (
                  <div
                    key={fb.id}
                    className="p-3 rounded-lg bg-zinc-50 dark:bg-surface-950 border border-zinc-200 dark:border-surface-800 text-xs flex items-center justify-between"
                  >
                    <div>
                      <span className="font-bold uppercase text-indigo-500">{fb.feature_key}</span>
                      <span className="mx-2 text-zinc-400">•</span>
                      <span className="text-zinc-800 dark:text-zinc-200">{fb.comment || fb.rating}</span>
                    </div>
                    <span className="px-2 py-0.5 rounded bg-emerald-500/10 text-emerald-400 font-medium">
                      {fb.rating}
                    </span>
                  </div>
                ))}
              </div>
            )}
          </div>
        </div>
      )}
    </div>
  )
}
