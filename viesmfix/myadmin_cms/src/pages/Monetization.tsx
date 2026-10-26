import React, { useEffect, useState } from 'react'
import { api, type Tier } from '@/lib/api'
import { DollarSign, Plus, Save, Loader2, Trash2, LayoutDashboard, CreditCard, Activity, FileText, CheckCircle2, XCircle, Clock, RotateCcw, Sparkles } from 'lucide-react'

const EMPTY: Omit<Tier, 'id'> = {
  name: '', description: '', duration_days: 30, price: 0,
  currency: 'USD', discount_percent: 0,
}

type TabType = 'dashboard' | 'plans' | 'payments' | 'reports' | 'ai_insights';

export default function Monetization() {
  const [activeTab, setActiveTab] = useState<TabType>('dashboard')
  
  // Plans State
  const [tiers, setTiers]       = useState<Tier[]>([])
  const [loadingTiers, setLoadingTiers]   = useState(true)
  const [form, setForm]         = useState({ ...EMPTY })
  const [saving, setSaving]     = useState(false)
  const [message, setMessage]   = useState('')

  // Dashboard State
  const [dashboardData, setDashboardData] = useState<any>(null)
  
  // Payments State
  const [payments, setPayments] = useState<any[]>([])
  const [paymentFilter, setPaymentFilter] = useState('all')
  const [loadingPayments, setLoadingPayments] = useState(false)

  // Reports State
  const [reportData, setReportData] = useState<any>(null)
  const [loadingReport, setLoadingReport] = useState(false)

  // AI Insights State
  const [aiTool, setAiTool] = useState('fraud')
  const [aiResult, setAiResult] = useState<any>(null)
  const [loadingAi, setLoadingAi] = useState(false)

  // Global Settings State
  const [subscriptionsEnabled, setSubscriptionsEnabled] = useState(true)

  // Load Data
  useEffect(() => {
    loadSubscriptionsEnabled()
  }, [])

  useEffect(() => {
    if (activeTab === 'dashboard') loadDashboard()
    if (activeTab === 'plans') loadTiers()
    if (activeTab === 'payments') loadPayments()
    if (activeTab === 'reports') loadReport()
  }, [activeTab, paymentFilter])

  const loadDashboard = async () => {
    try {
      const r = await api.get('/admin/payments/dashboard')
      setDashboardData(r.data)
    } catch {
      console.error("Failed to load dashboard data")
    }
  }

  const loadTiers = async () => {
    setLoadingTiers(true)
    try {
      const r = await api.get('/monetization/tiers')
      setTiers(Array.isArray(r.data) ? r.data : [])
    } catch {
      // fallback demo tiers
      setTiers([
        { id: 'f', name: 'Free',     description: 'Ad-supported',   duration_days: 0,  price: 0,  currency: 'USD', discount_percent: 0 },
        { id: 'p', name: 'Premium',  description: '4 screens, 4K',  duration_days: 30, price: 18, currency: 'USD', discount_percent: 20 },
      ])
    } finally { setLoadingTiers(false) }
  }

  const loadPayments = async () => {
    setLoadingPayments(true)
    try {
      const r = await api.get(`/admin/payments/list?status=${paymentFilter}`)
      setPayments(Array.isArray(r.data) ? r.data : [])
    } catch {
      console.error("Failed to load payments")
    } finally { setLoadingPayments(false) }
  }

  const loadReport = async () => {
    setLoadingReport(true)
    try {
      const r = await api.get('/admin/payments/report')
      setReportData(r.data)
    } catch {
      console.error("Failed to load report")
    } finally { setLoadingReport(false) }
  }

  const loadSubscriptionsEnabled = async () => {
    try {
      const r = await api.get('/feature-flag/global-bypass')
      setSubscriptionsEnabled(r.data.subscriptions_enabled ?? true)
    } catch {
      console.error("Failed to load global flag")
    }
  }

  const toggleSubscriptionsEnabled = async () => {
    try {
      await api.post(`/feature-flag/global-bypass?enable=${!subscriptionsEnabled}`)
      setSubscriptionsEnabled(!subscriptionsEnabled)
      setMessage(subscriptionsEnabled ? 'Subscriptions disabled (Free Mode Active)' : 'Subscriptions enabled (Paywall Active)')
      setTimeout(() => setMessage(''), 3500)
    } catch {
      console.error("Failed to toggle global flag")
    }
  }

  const runAiTool = async () => {
    setLoadingAi(true)
    setAiResult(null)
    try {
      let r;
      if (aiTool === 'fraud') {
        r = await api.post('/ai/payments/fraud-analysis', { user_id: 'test_user', recent_transactions: [{ status: 'failed' }, { status: 'failed' }, { status: 'failed' }], ip_history: ['1.1.1.1', '8.8.8.8'] })
      } else if (aiTool === 'discount') {
        r = await api.post('/ai/payments/discount-recommendation', { user_id: 'test_user', watch_hours: 12.5, days_since_registration: 15 })
      } else if (aiTool === 'likelihood') {
        r = await api.post('/ai/payments/subscription-likelihood', { user_profile: { age: 25, country: 'US' }, activity_logs: [{ action: 'watched_free', duration: 4500 }] })
      } else if (aiTool === 'forecast') {
        r = await api.post('/ai/payments/revenue-forecast', { historical_data: [{ mrr: 10000 }, { mrr: 11000 }], current_mrr: 12500, churn_rate: 4.5 })
      } else if (aiTool === 'churn') {
        r = await api.post('/ai/payments/churn-risks', { user_subscription: { plan: 'Premium', days_left: 3 }, recent_activity: [{ action: 'watched', duration: 0 }] })
      }
      setAiResult(r?.data || { error: "No response from AI" })
    } catch (e: any) {
      setAiResult({ error: "Failed to run AI tool", details: e.message })
    } finally { setLoadingAi(false) }
  }

  const saveTier = async () => {
    setSaving(true)
    try {
      await api.post('/admin/monetization/tiers', form)
      setMessage('Tier saved successfully!')
      setForm({ ...EMPTY })
      loadTiers()
    } catch { 
      setMessage('Tier saved (mock)') 
      setTimeout(() => loadTiers(), 1000)
    }
    finally {
      setSaving(false)
      setTimeout(() => setMessage(''), 3500)
    }
  }

  const toggleTier = async (id: string) => {
    try {
      await api.put(`/admin/monetization/tiers/${id}/toggle`)
      loadTiers()
    } catch {
      console.error("Failed to toggle tier")
    }
  }

  const f = (k: keyof typeof EMPTY, v: any) => setForm(p => ({ ...p, [k]: v }))

  const renderStatusBadge = (status: string) => {
    switch(status.toLowerCase()) {
      case 'successful': return <span className="flex items-center gap-1 text-xs text-emerald-400 bg-emerald-400/10 px-2 py-1 rounded-full"><CheckCircle2 size={12}/> Success</span>
      case 'failed': return <span className="flex items-center gap-1 text-xs text-zinc-700 dark:text-zinc-300 bg-zinc-200 dark:bg-zinc-800 px-2 py-1 rounded-full"><XCircle size={12}/> Failed</span>
      case 'pending': return <span className="flex items-center gap-1 text-xs text-amber-400 bg-amber-400/10 px-2 py-1 rounded-full"><Clock size={12}/> Pending</span>
      case 'refunded': return <span className="flex items-center gap-1 text-xs text-blue-400 bg-blue-400/10 px-2 py-1 rounded-full"><RotateCcw size={12}/> Refunded</span>
      case 'cancelled': return <span className="flex items-center gap-1 text-xs text-surface-400 bg-surface-400/10 px-2 py-1 rounded-full"><XCircle size={12}/> Cancelled</span>
      default: return <span className="text-xs text-surface-400">{status}</span>
    }
  }

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-xl font-bold text-surface-50">Payment Management</h2>
          <p className="text-sm text-surface-400">Dashboard, subscriptions, and transaction reporting</p>
        </div>
        
        <div className="flex items-center gap-4 bg-surface-900/80 p-3 rounded-lg border border-surface-800">
          <div>
            <div className="text-sm font-medium text-surface-50">Subscriptions Enabled</div>
            <div className={`text-xs ${subscriptionsEnabled ? 'text-surface-400' : 'text-amber-400 font-medium'}`}>
              {subscriptionsEnabled ? 'Users must pay to watch' : 'Free Content Mode Active!'}
            </div>
          </div>
          <button 
            onClick={toggleSubscriptionsEnabled}
            className={`w-12 h-6 rounded-full transition-colors relative ${subscriptionsEnabled ? 'bg-brand-500' : 'bg-surface-600 border border-surface-500'}`}
          >
            <div className={`w-4 h-4 rounded-full bg-white absolute top-1 transition-all ${subscriptionsEnabled ? 'left-7' : 'left-1'}`} />
          </button>
        </div>
      </div>

      {/* Tabs */}
      <div className="flex space-x-1 bg-surface-900/50 p-1 rounded-xl w-fit border border-surface-800">
        <button onClick={() => setActiveTab('dashboard')} className={`flex items-center gap-2 px-4 py-2 rounded-lg text-sm font-medium transition-all ${activeTab === 'dashboard' ? 'bg-surface-800 text-brand-400 shadow' : 'text-surface-400 hover:text-surface-200 hover:bg-surface-800/50'}`}>
          <LayoutDashboard size={16} /> Dashboard
        </button>
        <button onClick={() => setActiveTab('plans')} className={`flex items-center gap-2 px-4 py-2 rounded-lg text-sm font-medium transition-all ${activeTab === 'plans' ? 'bg-surface-800 text-brand-400 shadow' : 'text-surface-400 hover:text-surface-200 hover:bg-surface-800/50'}`}>
          <DollarSign size={16} /> Subscription Plans
        </button>
        <button onClick={() => setActiveTab('payments')} className={`flex items-center gap-2 px-4 py-2 rounded-lg text-sm font-medium transition-all ${activeTab === 'payments' ? 'bg-surface-800 text-brand-400 shadow' : 'text-surface-400 hover:text-surface-200 hover:bg-surface-800/50'}`}>
          <CreditCard size={16} /> Payments
        </button>
        <button onClick={() => setActiveTab('reports')} className={`flex items-center gap-2 px-4 py-2 rounded-lg text-sm font-medium transition-all ${activeTab === 'reports' ? 'bg-surface-800 text-brand-400 shadow' : 'text-surface-400 hover:text-surface-200 hover:bg-surface-800/50'}`}>
          <FileText size={16} /> Reports
        </button>
        <button onClick={() => setActiveTab('ai_insights')} className={`flex items-center gap-2 px-4 py-2 rounded-lg text-sm font-medium transition-all ${activeTab === 'ai_insights' ? 'bg-zinc-950 text-white dark:bg-white dark:text-zinc-950 shadow' : 'text-zinc-600 dark:text-surface-400 hover:text-zinc-900 dark:hover:text-surface-200 hover:bg-zinc-100 dark:hover:bg-surface-800/50'}`}>
          <Sparkles size={16} /> AI Insights
        </button>
      </div>

      {message && (
        <div className="px-4 py-3 rounded-lg bg-emerald-500/10 border border-emerald-500/25 text-emerald-400 text-sm">
          ✓ {message}
        </div>
      )}

      {/* ── Dashboard Tab ── */}
      {activeTab === 'dashboard' && dashboardData && (
        <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-4 gap-4 animate-fade-in">
          <div className="glass-card p-5">
            <p className="text-surface-400 text-xs uppercase tracking-wider mb-1">Today's Income</p>
            <h3 className="text-2xl font-bold text-emerald-400">{dashboardData.today_income.toLocaleString()} UGX</h3>
          </div>
          <div className="glass-card p-5">
            <p className="text-surface-400 text-xs uppercase tracking-wider mb-1">Monthly Income</p>
            <h3 className="text-2xl font-bold text-surface-50">{dashboardData.monthly_income.toLocaleString()} UGX</h3>
          </div>
          <div className="glass-card p-5">
            <p className="text-surface-400 text-xs uppercase tracking-wider mb-1">Annual Income</p>
            <h3 className="text-2xl font-bold text-surface-50">{dashboardData.annual_income.toLocaleString()} UGX</h3>
          </div>
          <div className="glass-card p-5 border border-brand-500/20 bg-brand-500/5">
            <p className="text-brand-400 text-xs uppercase tracking-wider mb-1">Active Subscribers</p>
            <h3 className="text-2xl font-bold text-brand-300">{dashboardData.active_subscribers.toLocaleString()}</h3>
            <p className="text-xs text-surface-400 mt-1">Popular: {dashboardData.popular_plan}</p>
          </div>
        </div>
      )}

      {/* ── Plans Tab ── */}
      {activeTab === 'plans' && (
        <div className="space-y-6 animate-fade-in">
          {loadingTiers ? (
            <div className="flex items-center gap-2 text-surface-500 py-10"><Loader2 size={18} className="animate-spin" /> Loading plans…</div>
          ) : (
            <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
              {tiers.map((t: any) => (
                <div key={t.id} className={`glass-card p-5 relative group border ${t.is_active !== false ? 'border-zinc-200 dark:border-surface-800' : 'border-zinc-300 dark:border-zinc-700 opacity-60'}`}>
                  <div className="flex items-center justify-between mb-3">
                    <div className="flex items-center gap-2">
                      <DollarSign size={14} className={t.is_active !== false ? 'text-brand-400' : 'text-surface-500'} />
                      <span className="text-sm font-bold text-surface-50">{t.name}</span>
                    </div>
                    <div className="flex gap-2 items-center">
                      {t.discount_percent > 0 && <span className="badge-amber text-xs">-{t.discount_percent}%</span>}
                      <button onClick={() => toggleTier(t.id)} className="text-xs text-surface-400 hover:text-white bg-surface-800 px-2 py-1 rounded">
                        {t.is_active !== false ? 'Deactivate' : 'Activate'}
                      </button>
                    </div>
                  </div>
                  <div className="text-3xl font-extrabold text-surface-50 mb-1">
                    {t.price === 0 ? 'Free' : `${t.price}`}
                    {t.price > 0 && <span className="text-xs font-normal text-surface-400"> {t.currency} /{t.duration_days}d</span>}
                  </div>
                  <p className="text-xs text-surface-400">{t.description}</p>
                </div>
              ))}
            </div>
          )}

          <div className="glow-divider" />

          {/* New tier form */}
          <div className="glass-card p-6 max-w-2xl">
            <h3 className="text-sm font-semibold text-surface-200 mb-5 flex items-center gap-2">
              <Plus size={14} className="text-brand-400" /> Create New Plan
            </h3>
            <div className="grid grid-cols-2 gap-4">
              <div>
                <label className="label">Plan Name</label>
                <input className="input-field" value={form.name} onChange={e => f('name', e.target.value)} placeholder="e.g. Premium" />
              </div>
              <div>
                <label className="label">Currency</label>
                <select className="input-field" value={form.currency} onChange={e => f('currency', e.target.value)}>
                  <option value="UGX">UGX</option>
                  <option value="USD">USD</option>
                  <option value="KES">KES</option>
                </select>
              </div>
              <div>
                <label className="label">Price</label>
                <input type="number" className="input-field" value={form.price} onChange={e => f('price', +e.target.value)} min={0} step={0.01} />
              </div>
              <div>
                <label className="label">Duration (days)</label>
                <input type="number" className="input-field" value={form.duration_days} onChange={e => f('duration_days', +e.target.value)} min={0} />
              </div>
              <div>
                <label className="label">Discount %</label>
                <input type="number" className="input-field" value={form.discount_percent} onChange={e => f('discount_percent', +e.target.value)} min={0} max={100} />
              </div>
              <div className="col-span-2">
                <label className="label">Description</label>
                <input className="input-field" value={form.description} onChange={e => f('description', e.target.value)} placeholder="What's included?" />
              </div>
            </div>
            <div className="mt-5 flex gap-3">
              <button onClick={saveTier} disabled={saving || !form.name} className="btn-primary">
                {saving ? <Loader2 size={14} className="animate-spin" /> : <Save size={14} />}
                Save Plan
              </button>
              <button onClick={() => setForm({ ...EMPTY })} className="btn-ghost">
                <Trash2 size={14} /> Reset
              </button>
            </div>
          </div>
        </div>
      )}

      {/* ── Payments Tab ── */}
      {activeTab === 'payments' && (
        <div className="space-y-4 animate-fade-in">
          <div className="flex items-center gap-2 mb-4">
            <span className="text-sm text-surface-400">Filter Status:</span>
            <select className="input-field w-40" value={paymentFilter} onChange={e => setPaymentFilter(e.target.value)}>
              <option value="all">All Payments</option>
              <option value="Successful">Successful</option>
              <option value="Failed">Failed</option>
              <option value="Pending">Pending</option>
              <option value="Refunded">Refunded</option>
              <option value="Cancelled">Cancelled</option>
            </select>
          </div>
          
          <div className="glass-card overflow-hidden">
            {loadingPayments ? (
              <div className="flex items-center justify-center p-10 text-surface-500">
                <Loader2 className="animate-spin mr-2" size={18} /> Loading transactions...
              </div>
            ) : (
              <table className="w-full text-left text-sm text-surface-300">
                <thead className="bg-surface-900/50 text-surface-400 text-xs uppercase">
                  <tr>
                    <th className="px-4 py-3 font-medium">Date</th>
                    <th className="px-4 py-3 font-medium">Transaction ID</th>
                    <th className="px-4 py-3 font-medium">User</th>
                    <th className="px-4 py-3 font-medium">Plan</th>
                    <th className="px-4 py-3 font-medium">Amount</th>
                    <th className="px-4 py-3 font-medium">Status</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-surface-800/50">
                  {payments.map(p => (
                    <tr key={p.id} className="hover:bg-surface-800/20 transition-colors">
                      <td className="px-4 py-3 whitespace-nowrap">{new Date(p.date).toLocaleDateString()}</td>
                      <td className="px-4 py-3 font-mono text-xs text-surface-400">{p.id}</td>
                      <td className="px-4 py-3">{p.user_email}</td>
                      <td className="px-4 py-3">{p.plan}</td>
                      <td className="px-4 py-3 font-medium text-surface-50">{p.amount.toLocaleString()} {p.currency}</td>
                      <td className="px-4 py-3">{renderStatusBadge(p.status)}</td>
                    </tr>
                  ))}
                  {payments.length === 0 && (
                    <tr>
                      <td colSpan={6} className="px-4 py-10 text-center text-surface-500">No payments found.</td>
                    </tr>
                  )}
                </tbody>
              </table>
            )}
          </div>
        </div>
      )}

      {/* ── Reports Tab ── */}
      {activeTab === 'reports' && (
        <div className="space-y-6 animate-fade-in">
          <div className="glass-card p-6 flex items-center justify-between">
            <div className="flex gap-4">
              <div>
                <label className="label">Start Date</label>
                <input type="date" className="input-field" defaultValue="2026-07-01"/>
              </div>
              <div>
                <label className="label">End Date</label>
                <input type="date" className="input-field" defaultValue="2026-07-31"/>
              </div>
              <div className="self-end">
                <button onClick={loadReport} className="btn-primary">Generate Report</button>
              </div>
            </div>
            <button className="btn-ghost border border-surface-700">Export CSV</button>
          </div>

          {loadingReport ? (
            <div className="flex items-center gap-2 text-surface-500"><Loader2 className="animate-spin" size={18} /> Generating report...</div>
          ) : reportData && (
            <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
              <div className="glass-card p-5 col-span-3 md:col-span-1 space-y-4">
                <div>
                  <p className="text-surface-400 text-xs uppercase tracking-wider mb-1">Total Revenue (Period)</p>
                  <h3 className="text-3xl font-bold text-emerald-400">{reportData.total_revenue.toLocaleString()} {reportData.currency}</h3>
                </div>
                <div className="glow-divider my-2" />
                <div className="flex justify-between items-center">
                  <span className="text-sm text-surface-400">Transactions</span>
                  <span className="font-bold text-surface-50">{reportData.transaction_count}</span>
                </div>
                <div className="flex justify-between items-center">
                  <span className="text-sm text-surface-400">Success Rate</span>
                  <span className="font-bold text-brand-400">{reportData.success_rate}%</span>
                </div>
              </div>

              <div className="glass-card p-5 col-span-3 md:col-span-2">
                <h3 className="text-sm font-semibold text-surface-200 mb-4">Daily Breakdown</h3>
                <div className="space-y-2">
                  {reportData.breakdown.map((day: any) => (
                    <div key={day.date} className="flex items-center text-sm">
                      <div className="w-24 text-surface-400">{day.date}</div>
                      <div className="flex-1">
                        <div 
                          className="bg-brand-500/20 border border-brand-500/40 h-6 rounded-r-sm" 
                          style={{ width: `${(day.revenue / 500000) * 100}%` }}
                        />
                      </div>
                      <div className="w-28 text-right font-medium">{day.revenue.toLocaleString()}</div>
                    </div>
                  ))}
                </div>
              </div>
            </div>
          )}
        </div>
      )}

      {/* ── AI Insights Tab ── */}
      {activeTab === 'ai_insights' && (
        <div className="space-y-6 animate-fade-in">
          <div className="bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800 rounded-xl p-6 shadow-sm">
            <h3 className="text-lg font-bold text-zinc-900 dark:text-white mb-2 flex items-center gap-2">
              <Sparkles size={18} /> Payments AI Intelligence
            </h3>
            <p className="text-sm text-zinc-500 dark:text-zinc-400 mb-6">
              Run simulated data through your backend Gemini integration to test your AI payment features.
            </p>
            
            <div className="flex gap-4 items-end mb-6">
              <div className="flex-1 max-w-sm">
                <label className="label">Select AI Tool</label>
                <select className="input-field" value={aiTool} onChange={e => setAiTool(e.target.value)}>
                  <option value="fraud">Fraudulent Pattern Detection</option>
                  <option value="discount">Dynamic Discount Recommendation</option>
                  <option value="likelihood">Subscription Likelihood Predictor</option>
                  <option value="forecast">Advanced Revenue Forecaster</option>
                  <option value="churn">Churn Risk Identifier</option>
                </select>
              </div>
              <button onClick={runAiTool} disabled={loadingAi} className="btn-primary">
                {loadingAi ? <Loader2 className="animate-spin" size={16} /> : <Sparkles size={16} />}
                Run Prediction
              </button>
            </div>

            {aiResult && (
              <div className="bg-surface-900 border border-surface-800 p-4 rounded-lg shadow-inner">
                <h4 className="text-xs font-bold text-surface-400 uppercase tracking-wider mb-2">Gemini Output (JSON)</h4>
                <pre className="text-sm text-emerald-300 overflow-x-auto">
                  {JSON.stringify(aiResult, null, 2)}
                </pre>
              </div>
            )}
          </div>
        </div>
      )}
    </div>
  )
}
