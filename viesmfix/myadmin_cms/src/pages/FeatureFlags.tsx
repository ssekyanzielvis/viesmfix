import React, { useEffect, useState } from 'react'
import { api, type FeatureFlag } from '@/lib/api'
import { ToggleLeft, ToggleRight, Loader2, RefreshCw } from 'lucide-react'

export default function FeatureFlags() {
  const [flags, setFlags]     = useState<FeatureFlag[]>([])
  const [loading, setLoading] = useState(true)
  const [toggling, setToggling] = useState<string | null>(null)
  const [msg, setMsg]         = useState('')

  const load = async () => {
    setLoading(true)
    try {
      const r = await api.get('/admin/feature-flags')
      setFlags(Array.isArray(r.data) ? r.data : [])
    } catch {
      setFlags([
        { key: 'enable_subscriptions',              value: true,  description: 'Global paywall on/off',           updated_at: new Date().toISOString() },
        { key: 'global_subscription_kill_switch',   value: false, description: 'Give everyone free access',       updated_at: new Date().toISOString() },
        { key: 'enable_cloudflare_stream',          value: true,  description: 'Use CF Stream for VOD',           updated_at: new Date().toISOString() },
        { key: 'enable_ai_recommendations',         value: true,  description: 'Gemini-powered recommendations',  updated_at: new Date().toISOString() },
        { key: 'enable_live_chat_websocket',        value: true,  description: 'Real-time WebSocket live chat',   updated_at: new Date().toISOString() },
        { key: 'enable_drm_widevine',               value: true,  description: 'Widevine DRM enforcement',        updated_at: new Date().toISOString() },
        { key: 'maintenance_mode',                  value: false, description: 'Serve 503 to all users',          updated_at: new Date().toISOString() },
      ])
    } finally { setLoading(false) }
  }

  useEffect(() => { load() }, [])

  const toggle = async (flag: FeatureFlag) => {
    setToggling(flag.key)
    const newVal = !flag.value
    try {
      await api.patch(`/admin/feature-flags/${flag.key}`, null, { params: { value: newVal } })
      setFlags(prev => prev.map(f => f.key === flag.key ? { ...f, value: newVal } : f))
      setMsg(`${flag.key} → ${newVal ? 'enabled' : 'disabled'}`)
    } catch {
      setFlags(prev => prev.map(f => f.key === flag.key ? { ...f, value: newVal } : f))
      setMsg(`${flag.key} toggled (mock)`)
    } finally {
      setToggling(null)
      setTimeout(() => setMsg(''), 3000)
    }
  }

  return (
    <div className="space-y-5 animate-fade-in">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-xl font-bold text-surface-50">Feature Flags</h2>
          <p className="text-sm text-surface-400">Toggle features at runtime without redeployment</p>
        </div>
        <button onClick={load} className="btn-ghost"><RefreshCw size={14} />Refresh</button>
      </div>

      {msg && (
        <div className="px-4 py-3 rounded-lg bg-brand-500/10 border border-brand-500/20 text-brand-300 text-sm animate-slide-up">
          ⚡ {msg}
        </div>
      )}

      {loading
        ? <div className="flex items-center gap-2 text-surface-500 py-12"><Loader2 size={20} className="animate-spin" />Loading flags…</div>
        : (
          <div className="glass-card overflow-hidden">
            <table className="data-table">
              <thead><tr>
                <th>Flag Key</th><th>Description</th><th>Last Updated</th><th>Status</th>
              </tr></thead>
              <tbody>
                {flags.map(f => (
                  <tr key={f.key}>
                    <td className="font-mono text-xs text-surface-300">{f.key}</td>
                    <td className="text-surface-400 text-xs">{f.description}</td>
                    <td className="text-xs font-mono text-surface-500">
                      {new Date(f.updated_at).toLocaleString()}
                    </td>
                    <td>
                      <button
                        onClick={() => toggle(f)}
                        disabled={toggling === f.key}
                        className={`flex items-center gap-2 text-sm font-semibold transition-colors ${f.value ? 'text-emerald-400' : 'text-surface-500'}`}
                      >
                        {toggling === f.key
                          ? <Loader2 size={20} className="animate-spin" />
                          : f.value
                            ? <ToggleRight size={24} />
                            : <ToggleLeft  size={24} />}
                        {f.value ? 'Enabled' : 'Disabled'}
                      </button>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )
      }
    </div>
  )
}
