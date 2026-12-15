import React, { useEffect, useState } from 'react'
import { api } from '@/lib/api'
import {
  CreditCard, DollarSign, Users, Shield, Gift, Globe, Percent,
  Smartphone, CheckCircle2, XCircle, RefreshCw, AlertTriangle,
  FileText, RotateCcw, Layers, Sliders, Plus, Trash2, Award
} from 'lucide-react'

type TabKey =
  | 'overview'
  | 'plans'
  | 'pricing'
  | 'subscribers'
  | 'access'
  | 'global_free'
  | 'payments'
  | 'promotions'
  | 'devices'

export default function Monetization() {
  const [activeTab, setActiveTab] = useState<TabKey>('overview')
  const [loading, setLoading] = useState<boolean>(true)
  const [reportCurrency, setReportCurrency] = useState<'UGX' | 'USD'>('UGX')
  const [toast, setToast] = useState<{ type: 'success' | 'error'; text: string } | null>(null)

  // State payloads
  const [overview, setOverview] = useState<any>(null)
  const [plansCatalog, setPlansCatalog] = useState<any>(null)
  const [billingRules, setBillingRules] = useState<any>(null)
  const [subscribers, setSubscribers] = useState<any[]>([])
  const [compGrants, setCompGrants] = useState<any[]>([])
  const [accessGroups, setAccessGroups] = useState<any[]>([])
  const [groupMemberships, setGroupMemberships] = useState<any[]>([])
  const [globalPolicy, setGlobalPolicy] = useState<any>(null)
  const [payments, setPayments] = useState<any[]>([])
  const [invoices, setInvoices] = useState<any[]>([])
  const [refunds, setRefunds] = useState<any[]>([])
  const [promotions, setPromotions] = useState<any[]>([])
  const [devicesDownloads, setDevicesDownloads] = useState<{ devices: any[]; downloads: any[] }>({
    devices: [],
    downloads: [],
  })

  // Forms
  const [editingPlan, setEditingPlan] = useState<any | null>(null)
  const [multipliersForm, setMultipliersForm] = useState({
    daily_multiplier: '1.0000',
    weekly_multiplier: '0.9500',
    monthly_multiplier: '0.9300',
    yearly_multiplier: '0.9000',
    default_daily_price_ugx: '1000.00',
    usd_to_ugx_rate: '3700.0000',
    grace_period_days: 3,
    price_protection_enabled: true,
  })
  const [previewDailyUgx, setPreviewDailyUgx] = useState<number>(1000)

  const [grantForm, setGrantForm] = useState({
    user_identifier: '',
    tier_code: 'DIAMOND',
    grant_type: 'complimentary',
    duration_days: 30,
    reason: '',
  })

  const [groupMemberForm, setGroupMemberForm] = useState({
    group_id: '',
    user_identifier: '',
    duration_days: 30,
    reason: 'Added by admin via Subscription Control Center',
  })

  const [globalFreeForm, setGlobalFreeForm] = useState({
    free_access_enabled: false,
    effective_tier_code: 'GOLD',
    eligible_user_segment: 'all_authenticated',
    pause_new_billing: false,
    banner_message: 'Free Access Mode is active! Enjoy complimentary streaming.',
    reason: '',
    confirm_activation: false,
  })

  const [promoForm, setPromoForm] = useState({
    code: '',
    name: '',
    description: '',
    discount_type: 'percentage',
    discount_value: '10',
    first_time_only: false,
    max_redemptions: '',
  })

  const [quickFreePromo, setQuickFreePromo] = useState({
    tier_code: 'GOLD',
    duration_days: 7,
    banner_message: 'Limited-Time Promo: Gold package is FREE for 7 days!',
    eligible_user_segment: 'all_authenticated',
    submitting: false,
  })
  const [showCreatePlanModal, setShowCreatePlanModal] = useState(false)
  const [creatingPlan, setCreatingPlan] = useState(false)
  const [newPlanForm, setNewPlanForm] = useState({
    code: 'FAMILY',
    name: 'Family',
    description: 'Households — Multiple individual profiles, kids PIN controls & 5 concurrent streams.',
    daily_base_price_ugx: '2000',
    daily_base_price_usd: '0.55',
    max_stream_quality: '4K',
    max_concurrent_streams: 5,
    max_registered_devices: 10,
    max_profiles: 6,
    max_active_downloads: 60,
    ads_enabled: false,
    can_manage_household_profiles: true,
    can_watch_limited_catalog: true,
    can_watch_premium_movies: true,
    can_watch_premium_sports: true,
    can_download: true,
    can_use_advanced_ai: true,
    can_use_movie_dna: true,
  })

  const handleCreatePlan = async (e: React.FormEvent) => {
    e.preventDefault()
    setCreatingPlan(true)
    try {
      await api.post('/admin/subscriptions/plans', {
        code: newPlanForm.code.trim().toUpperCase(),
        name: newPlanForm.name.trim(),
        description: newPlanForm.description.trim(),
        daily_base_price_ugx: Number(newPlanForm.daily_base_price_ugx || 0),
        daily_base_price_usd: Number(newPlanForm.daily_base_price_usd || 0),
        supported_periods:
          newPlanForm.code.trim().toUpperCase() === 'FREE'
            ? ['monthly']
            : ['daily', 'weekly', 'monthly', 'yearly'],
        entitlements: {
          max_stream_quality: newPlanForm.max_stream_quality,
          max_concurrent_streams: Number(newPlanForm.max_concurrent_streams),
          max_registered_devices: Number(newPlanForm.max_registered_devices),
          max_profiles: Number(newPlanForm.max_profiles),
          max_active_downloads: Number(newPlanForm.max_active_downloads),
          max_download_quality: Number(newPlanForm.max_active_downloads) > 0 ? '1080p' : 'none',
          ads_enabled: newPlanForm.ads_enabled,
          can_watch_limited_catalog: newPlanForm.can_watch_limited_catalog,
          can_watch_standard_movies: newPlanForm.code.trim().toUpperCase() !== 'FREE',
          can_watch_premium_movies: newPlanForm.can_watch_premium_movies,
          can_watch_standard_series: newPlanForm.code.trim().toUpperCase() !== 'FREE',
          can_watch_premium_series: newPlanForm.can_watch_premium_movies,
          can_watch_live_sports: newPlanForm.code.trim().toUpperCase() !== 'FREE',
          can_watch_premium_sports: newPlanForm.can_watch_premium_sports,
          can_download: newPlanForm.can_download,
          can_use_advanced_ai: newPlanForm.can_use_advanced_ai,
          can_use_movie_dna: newPlanForm.can_use_movie_dna,
          can_manage_household_profiles: newPlanForm.can_manage_household_profiles,
        },
        is_active: true,
      })
      showNotice('success', `Package "${newPlanForm.name}" created with decoupled entitlements!`)
      setShowCreatePlanModal(false)
      await loadAll()
    } catch (err: any) {
      showNotice('error', err?.response?.data?.detail || 'Failed to create subscription package.')
    } finally {
      setCreatingPlan(false)
    }
  }

  const handleLaunchQuickFreePromo = async (tierCode: string, days: number, enabled = true) => {
    setQuickFreePromo(prev => ({ ...prev, submitting: true }))
    try {
      await api.post(`/admin/subscriptions/plans/${tierCode}/promotional-free`, {
        enabled,
        duration_days: days,
        eligible_user_segment: quickFreePromo.eligible_user_segment,
        banner_message: enabled
          ? quickFreePromo.banner_message || `${tierCode} streaming is FREE for ${days} days!`
          : 'Promotional free access ended.',
      })
      showNotice(
        'success',
        enabled
          ? `${tierCode} package is now dynamically FREE for ${days} days (no app release needed)!`
          : `Promotional free period disabled.`
      )
      await loadAll()
    } catch (err: any) {
      showNotice('error', err?.response?.data?.detail || 'Failed to update promotional free access.')
    } finally {
      setQuickFreePromo(prev => ({ ...prev, submitting: false }))
    }
  }

  const handleTogglePlanStatus = async (plan: any) => {
    const nextActive = !plan.is_active
    try {
      await api.post(`/admin/subscriptions/plans/${plan.code}/toggle-status`, {
        is_active: nextActive,
      })
      showNotice('success', `${plan.name} package ${nextActive ? 'activated' : 'suspended'} dynamically.`)
      await loadAll()
    } catch (err: any) {
      showNotice('error', err?.response?.data?.detail || 'Could not toggle package status.')
    }
  }

  const showNotice = (type: 'success' | 'error', text: string) => {
    setToast({ type, text })
    setTimeout(() => setToast(null), 5000)
  }

  const loadAll = async () => {
    setLoading(true)
    try {
      const [
        ovRes,
        plRes,
        brRes,
        subRes,
        cgRes,
        agRes,
        gpRes,
        payRes,
        invRes,
        refRes,
        prRes,
        ddRes,
      ] = await Promise.all([
        api.get('/admin/subscriptions/overview').catch(() => ({ data: null })),
        api.get('/admin/subscriptions/plans?currency=UGX').catch(() => ({ data: null })),
        api.get('/admin/subscriptions/billing-rules').catch(() => ({ data: null })),
        api.get('/admin/subscriptions/subscribers').catch(() => ({ data: { subscribers: [] } })),
        api.get('/admin/subscriptions/complimentary-grants').catch(() => ({ data: { grants: [] } })),
        api.get('/admin/subscriptions/access-groups').catch(() => ({ data: { groups: [], memberships: [] } })),
        api.get('/admin/subscriptions/global-free-access').catch(() => ({ data: null })),
        api.get('/admin/payments/list').catch(() => ({ data: [] })),
        api.get('/admin/subscriptions/invoices').catch(() => ({ data: { invoices: [] } })),
        api.get('/admin/subscriptions/refunds').catch(() => ({ data: { refunds: [] } })),
        api.get('/admin/subscriptions/promotions').catch(() => ({ data: { promotions: [] } })),
        api.get('/admin/subscriptions/devices-downloads').catch(() => ({ data: { devices: [], downloads: [] } })),
      ])

      if (ovRes.data) setOverview(ovRes.data)
      if (plRes.data) setPlansCatalog(plRes.data)
      if (brRes.data) {
        setBillingRules(brRes.data)
        const p = brRes.data.periods || {}
        const m = brRes.data.meta || {}
        setMultipliersForm({
          daily_multiplier: p.daily?.discount_multiplier || '1.0000',
          weekly_multiplier: p.weekly?.discount_multiplier || '0.9500',
          monthly_multiplier: p.monthly?.discount_multiplier || '0.9300',
          yearly_multiplier: p.yearly?.discount_multiplier || '0.9000',
          default_daily_price_ugx: m.default_daily_price_ugx || '1000.00',
          usd_to_ugx_rate: m.usd_to_ugx_rate || '3700.0000',
          grace_period_days: m.grace_period_days ?? 3,
          price_protection_enabled: m.price_protection_enabled ?? true,
        })
      }
      setSubscribers(subRes.data?.subscribers || [])
      setCompGrants(cgRes.data?.grants || [])
      const groupsList = agRes.data?.groups || []
      setAccessGroups(groupsList)
      if (groupsList.length > 0 && !groupMemberForm.group_id) {
        setGroupMemberForm((prev) => ({ ...prev, group_id: groupsList[0].id }))
      }
      setGroupMemberships(agRes.data?.memberships || [])
      if (gpRes.data) {
        setGlobalPolicy(gpRes.data)
        setGlobalFreeForm({
          free_access_enabled: Boolean(gpRes.data.free_access_enabled),
          effective_tier_code: gpRes.data.effective_tier_code || 'GOLD',
          eligible_user_segment: gpRes.data.eligible_user_segment || 'all_authenticated',
          pause_new_billing: Boolean(gpRes.data.pause_new_billing),
          banner_message: gpRes.data.banner_message || 'Free Access Mode is active! Enjoy complimentary streaming.',
          reason: gpRes.data.reason || '',
          confirm_activation: Boolean(gpRes.data.free_access_enabled),
        })
      }
      setPayments(Array.isArray(payRes.data) ? payRes.data : [])
      setInvoices(invRes.data?.invoices || [])
      setRefunds(refRes.data?.refunds || [])
      setPromotions(prRes.data?.promotions || [])
      setDevicesDownloads({
        devices: ddRes.data?.devices || [],
        downloads: ddRes.data?.downloads || [],
      })
    } finally {
      setLoading(false)
    }
  }

  useEffect(() => {
    loadAll()
  }, [])

  const formatMoney = (val: string | number | undefined, cur: string = reportCurrency) => {
    const num = Number(val || 0)
    if (cur === 'UGX') {
      return `UGX ${Math.round(num).toLocaleString()}`
    }
    return `$${num.toLocaleString(undefined, { minimumFractionDigits: 2, maximumFractionDigits: 2 })}`
  }

  const handleSavePlan = async () => {
    if (!editingPlan) return
    try {
      await api.put(`/admin/subscriptions/plans/${editingPlan.tier_id}`, {
        name: editingPlan.name,
        description: editingPlan.description,
        daily_base_price_ugx: Number(editingPlan.daily_base_price_ugx),
        daily_base_price_usd: Number(editingPlan.daily_base_price_usd),
        entitlements: editingPlan.entitlements,
        is_active: editingPlan.is_active,
      })
      showNotice('success', `${editingPlan.name} plan and entitlements saved!`)
      setEditingPlan(null)
      await loadAll()
    } catch (e: any) {
      showNotice('error', e?.response?.data?.error || 'Failed to update plan')
    }
  }

  const handleSaveMultipliers = async (e: React.FormEvent) => {
    e.preventDefault()
    try {
      await api.put('/admin/subscriptions/billing-rules', {
        daily_multiplier: Number(multipliersForm.daily_multiplier),
        weekly_multiplier: Number(multipliersForm.weekly_multiplier),
        monthly_multiplier: Number(multipliersForm.monthly_multiplier),
        yearly_multiplier: Number(multipliersForm.yearly_multiplier),
        default_daily_price_ugx: Number(multipliersForm.default_daily_price_ugx),
        usd_to_ugx_rate: Number(multipliersForm.usd_to_ugx_rate),
        grace_period_days: Number(multipliersForm.grace_period_days),
        price_protection_enabled: multipliersForm.price_protection_enabled,
      })
      showNotice('success', 'Billing discount multipliers and pricing rules updated!')
      await loadAll()
    } catch (err: any) {
      showNotice('error', err?.response?.data?.error || 'Failed to save billing rules')
    }
  }

  const handleGrantComplimentary = async (e: React.FormEvent) => {
    e.preventDefault()
    try {
      await api.post('/admin/subscriptions/complimentary-grants', grantForm)
      showNotice('success', `Complimentary ${grantForm.tier_code} access granted!`)
      setGrantForm({ ...grantForm, user_identifier: '', reason: '' })
      await loadAll()
    } catch (err: any) {
      showNotice('error', err?.response?.data?.error || 'Failed to grant complimentary access')
    }
  }

  const handleAddGroupMember = async (e: React.FormEvent) => {
    e.preventDefault()
    if (!groupMemberForm.group_id) return
    try {
      await api.post(`/admin/subscriptions/access-groups/${groupMemberForm.group_id}/members`, {
        user_identifier: groupMemberForm.user_identifier,
        duration_days: Number(groupMemberForm.duration_days) || null,
        reason: groupMemberForm.reason,
      })
      showNotice('success', 'User added to access group!')
      setGroupMemberForm({ ...groupMemberForm, user_identifier: '' })
      await loadAll()
    } catch (err: any) {
      showNotice('error', err?.response?.data?.error || 'Failed to add user to group')
    }
  }

  const handleSaveGlobalFreeMode = async (e: React.FormEvent) => {
    e.preventDefault()
    try {
      await api.put('/admin/subscriptions/global-free-access', globalFreeForm)
      showNotice(
        'success',
        globalFreeForm.free_access_enabled
          ? `Global Free-Access Mode ENABLED (${globalFreeForm.effective_tier_code})`
          : 'Global Free-Access Mode DISABLED (normal subscription enforcement active)'
      )
      await loadAll()
    } catch (err: any) {
      showNotice('error', err?.response?.data?.error || 'Failed to update Global Free-Access Mode')
    }
  }

  const handleCreatePromotion = async (e: React.FormEvent) => {
    e.preventDefault()
    try {
      await api.post('/admin/subscriptions/promotions', {
        code: promoForm.code,
        name: promoForm.name,
        description: promoForm.description,
        discount_type: promoForm.discount_type,
        discount_value: Number(promoForm.discount_value),
        first_time_only: promoForm.first_time_only,
        max_redemptions: promoForm.max_redemptions ? Number(promoForm.max_redemptions) : null,
      })
      showNotice('success', `Promotion code ${promoForm.code.toUpperCase()} saved!`)
      setPromoForm({
        code: '',
        name: '',
        description: '',
        discount_type: 'percentage',
        discount_value: '10',
        first_time_only: false,
        max_redemptions: '',
      })
      await loadAll()
    } catch (err: any) {
      showNotice('error', err?.response?.data?.error || 'Failed to save promotion')
    }
  }

  const curRev = overview?.revenue_by_currency?.[reportCurrency] || {}
  const subStats = overview?.subscribers || {}

  return (
    <div className="space-y-6">
      {/* Top Banner & Controls */}
      <div className="flex flex-col md:flex-row md:items-center justify-between gap-4 bg-white dark:bg-surface-900 p-5 rounded-2xl border border-zinc-200 dark:border-surface-800">
        <div>
          <h1 className="text-2xl font-bold text-zinc-900 dark:text-white flex items-center gap-2">
            <CreditCard className="w-6 h-6 text-purple-500" />
            Enterprise Subscriptions, Billing & Entitlements
          </h1>
          <p className="text-sm text-zinc-500 dark:text-zinc-400 mt-1">
            Configure Silver, Gold & Diamond packages, dynamic pricing multipliers, multi-currency (UGX/USD), complimentary access, and real revenue analytics.
          </p>
        </div>
        <div className="flex items-center gap-3">
          {/* Currency Switcher */}
          <div className="inline-flex rounded-xl border border-zinc-300 dark:border-surface-700 p-1 bg-zinc-100 dark:bg-surface-800">
            {(['UGX', 'USD'] as const).map((cur) => (
              <button
                key={cur}
                onClick={() => setReportCurrency(cur)}
                className={`px-3 py-1.5 text-xs font-bold rounded-lg transition ${
                  reportCurrency === cur
                    ? 'bg-purple-600 text-white shadow-sm'
                    : 'text-zinc-600 dark:text-zinc-400 hover:text-zinc-900 dark:hover:text-white'
                }`}
              >
                {cur}
              </button>
            ))}
          </div>
          <button
            onClick={loadAll}
            className="inline-flex items-center gap-2 px-4 py-2 rounded-xl bg-zinc-900 text-white dark:bg-white dark:text-zinc-950 text-xs font-bold hover:opacity-90"
          >
            <RefreshCw className={`w-4 h-4 ${loading ? 'animate-spin' : ''}`} />
            Refresh
          </button>
        </div>
      </div>

      {toast && (
        <div
          className={`p-4 rounded-xl border flex items-center justify-between ${
            toast.type === 'success'
              ? 'bg-emerald-500/10 border-emerald-500/40 text-emerald-400'
              : 'bg-red-500/10 border-red-500/40 text-red-400'
          }`}
        >
          <span className="text-sm font-medium">{toast.text}</span>
          <button onClick={() => setToast(null)} className="text-xs underline">
            Dismiss
          </button>
        </div>
      )}

      {/* Navigation Tabs */}
      <div className="flex flex-wrap gap-2 border-b border-zinc-200 dark:border-surface-800 pb-3">
        {[
          { key: 'overview', label: 'Revenue & Analytics', icon: DollarSign },
          { key: 'plans', label: 'Packages & Entitlements', icon: Layers },
          { key: 'pricing', label: 'Pricing & Multipliers', icon: Sliders },
          { key: 'subscribers', label: 'Subscribers', icon: Users },
          { key: 'access', label: 'Complimentary & Groups', icon: Gift },
          { key: 'global_free', label: 'Global Free-Access Mode', icon: Globe },
          { key: 'payments', label: 'Payments, Invoices & Refunds', icon: FileText },
          { key: 'promotions', label: 'Promotions & Coupons', icon: Percent },
          { key: 'devices', label: 'Devices & Downloads', icon: Smartphone },
        ].map(({ key, label, icon: Icon }) => (
          <button
            key={key}
            onClick={() => setActiveTab(key as TabKey)}
            className={`inline-flex items-center gap-2 px-3.5 py-2 rounded-xl text-xs font-semibold transition ${
              activeTab === key
                ? 'bg-purple-600 text-white shadow-sm'
                : 'bg-white dark:bg-surface-900 text-zinc-600 dark:text-zinc-400 border border-zinc-200 dark:border-surface-800 hover:text-zinc-900 dark:hover:text-white'
            }`}
          >
            <Icon className="w-3.5 h-3.5" />
            {label}
          </button>
        ))}
      </div>

      {/* TAB 1: OVERVIEW & REAL REVENUE ANALYTICS */}
      {activeTab === 'overview' && (
        <div className="space-y-6">
          <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
            <div className="p-5 rounded-2xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800">
              <div className="text-xs font-semibold text-zinc-500 uppercase">
                Today Revenue ({reportCurrency})
              </div>
              <div className="text-2xl font-bold text-zinc-900 dark:text-white mt-2">
                {formatMoney(curRev.today_gross)}
              </div>
              <div className="text-xs text-zinc-400 mt-1">
                This Week: {formatMoney(curRev.week_gross)}
              </div>
            </div>

            <div className="p-5 rounded-2xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800">
              <div className="text-xs font-semibold text-zinc-500 uppercase">
                Monthly Revenue ({reportCurrency})
              </div>
              <div className="text-2xl font-bold text-emerald-500 mt-2">
                {formatMoney(curRev.month_gross)}
              </div>
              <div className="text-xs text-zinc-400 mt-1">
                Annual ({reportCurrency}): {formatMoney(curRev.year_gross)}
              </div>
            </div>

            <div className="p-5 rounded-2xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800">
              <div className="text-xs font-semibold text-zinc-500 uppercase">
                Net Revenue ({reportCurrency})
              </div>
              <div className="text-2xl font-bold text-purple-500 mt-2">
                {formatMoney(curRev.net_revenue)}
              </div>
              <div className="text-xs text-zinc-400 mt-1">
                Refunds: {formatMoney(curRev.total_refunds)} • Fees: {formatMoney(curRev.total_fees)}
              </div>
            </div>

            <div className="p-5 rounded-2xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800">
              <div className="text-xs font-semibold text-zinc-500 uppercase">
                Active Entitlement Holders
              </div>
              <div className="text-2xl font-bold text-zinc-900 dark:text-white mt-2">
                {(subStats.active_paid || 0) +
                  (subStats.complimentary_active || 0) +
                  (subStats.group_access_active || 0)}
              </div>
              <div className="text-xs text-zinc-400 mt-1">
                Paid: {subStats.active_paid || 0} • Comp: {subStats.complimentary_active || 0} • Groups:{' '}
                {subStats.group_access_active || 0}
              </div>
            </div>
          </div>

          {/* Breakdowns */}
          <div className="grid grid-cols-1 lg:grid-cols-3 gap-6">
            <div className="p-5 rounded-2xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800">
              <h3 className="text-sm font-bold text-zinc-900 dark:text-white mb-3">
                Revenue by Package (Silver / Gold / Diamond)
              </h3>
              <div className="space-y-2">
                {(overview?.revenue_by_plan || []).length === 0 ? (
                  <p className="text-xs text-zinc-500">No completed transactions recorded yet.</p>
                ) : (
                  (overview?.revenue_by_plan || []).map((item: any, idx: number) => (
                    <div
                      key={idx}
                      className="flex items-center justify-between p-2.5 rounded-xl bg-zinc-50 dark:bg-surface-800/60 text-xs"
                    >
                      <span className="font-bold text-zinc-800 dark:text-zinc-200">
                        {item.plan_code} ({item.currency})
                      </span>
                      <span className="text-zinc-500">{item.transactions} tx</span>
                      <span className="font-bold text-emerald-500">
                        {formatMoney(item.revenue, item.currency)}
                      </span>
                    </div>
                  ))
                )}
              </div>
            </div>

            <div className="p-5 rounded-2xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800">
              <h3 className="text-sm font-bold text-zinc-900 dark:text-white mb-3">
                Revenue by Billing Period
              </h3>
              <div className="space-y-2">
                {(overview?.revenue_by_period || []).length === 0 ? (
                  <p className="text-xs text-zinc-500">No period transactions recorded yet.</p>
                ) : (
                  (overview?.revenue_by_period || []).map((item: any, idx: number) => (
                    <div
                      key={idx}
                      className="flex items-center justify-between p-2.5 rounded-xl bg-zinc-50 dark:bg-surface-800/60 text-xs"
                    >
                      <span className="font-bold uppercase text-zinc-800 dark:text-zinc-200">
                        {item.billing_period} ({item.currency})
                      </span>
                      <span className="text-zinc-500">{item.transactions} tx</span>
                      <span className="font-bold text-purple-400">
                        {formatMoney(item.revenue, item.currency)}
                      </span>
                    </div>
                  ))
                )}
              </div>
            </div>

            <div className="p-5 rounded-2xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800">
              <h3 className="text-sm font-bold text-zinc-900 dark:text-white mb-3">
                Revenue by Payment Gateway & Method
              </h3>
              <div className="space-y-2">
                {(overview?.revenue_by_method || []).length === 0 ? (
                  <p className="text-xs text-zinc-500">No gateway transactions recorded yet.</p>
                ) : (
                  (overview?.revenue_by_method || []).map((item: any, idx: number) => (
                    <div
                      key={idx}
                      className="flex items-center justify-between p-2.5 rounded-xl bg-zinc-50 dark:bg-surface-800/60 text-xs"
                    >
                      <span className="font-bold text-zinc-800 dark:text-zinc-200">
                        {item.payment_method} ({item.provider})
                      </span>
                      <span className="text-zinc-500">{item.transactions} tx</span>
                      <span className="font-bold text-amber-400">
                        {formatMoney(item.revenue, item.currency)}
                      </span>
                    </div>
                  ))
                )}
              </div>
            </div>
          </div>
        </div>
      )}

      {/* TAB 2: SUBSCRIPTION PACKAGES & ENTITLEMENT EDITOR */}
      {activeTab === 'plans' && (
        <div className="space-y-6">
          {/* Header Action Bar: Decoupled Package Builder + Regional/International Payment Gateways */}
          <div className="flex flex-wrap items-center justify-between gap-3 p-4 rounded-2xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800">
            <div className="space-y-1">
              <div className="text-sm font-bold text-zinc-900 dark:text-white flex items-center gap-2">
                <Globe size={16} className="text-emerald-400" />
                Regional &amp; International Payment Ecosystem (Webhook-Verified Only)
              </div>
              <p className="text-xs text-zinc-500 dark:text-zinc-400">
                <strong>Uganda &amp; East Africa:</strong> MTN Mobile Money, Airtel Money, Visa, Mastercard, Pesapal 3.0 &nbsp;•&nbsp;
                <strong>International:</strong> Visa, Mastercard, Apple Pay, Google Pay, Global Cards (USD).
                Entitlements are decoupled from package names so features change without rewriting billing.
              </p>
            </div>
            <button
              type="button"
              onClick={() => setShowCreatePlanModal((v) => !v)}
              className="px-4 py-2 rounded-xl bg-purple-600 hover:bg-purple-500 text-white text-xs font-bold flex items-center gap-1.5"
            >
              <Plus size={14} /> {showCreatePlanModal ? 'Close Package Builder' : 'Create Package (e.g. Free / Family)'}
            </button>
          </div>

          {showCreatePlanModal && (
            <form
              onSubmit={handleCreatePlan}
              className="p-5 rounded-2xl bg-white dark:bg-surface-900 border-2 border-purple-500/60 space-y-4"
            >
              <div className="flex items-center justify-between">
                <h3 className="text-base font-bold text-zinc-900 dark:text-white">
                  Create Dynamic Subscription Package (Decoupled Entitlements)
                </h3>
                <span className="text-[11px] text-purple-400 font-semibold">
                  Changes go live immediately — no app update required
                </span>
              </div>
              <div className="grid grid-cols-1 md:grid-cols-3 gap-3">
                <div>
                  <label className="text-xs font-semibold text-zinc-400">Package Code</label>
                  <input
                    required
                    type="text"
                    value={newPlanForm.code}
                    onChange={(e) => setNewPlanForm({ ...newPlanForm, code: e.target.value.toUpperCase() })}
                    placeholder="FREE / FAMILY / STUDENT"
                    className="w-full mt-1 px-3 py-2 rounded-xl bg-zinc-100 dark:bg-surface-800 text-sm text-zinc-900 dark:text-white"
                  />
                </div>
                <div>
                  <label className="text-xs font-semibold text-zinc-400">Display Name</label>
                  <input
                    required
                    type="text"
                    value={newPlanForm.name}
                    onChange={(e) => setNewPlanForm({ ...newPlanForm, name: e.target.value })}
                    placeholder="Family"
                    className="w-full mt-1 px-3 py-2 rounded-xl bg-zinc-100 dark:bg-surface-800 text-sm text-zinc-900 dark:text-white"
                  />
                </div>
                <div>
                  <label className="text-xs font-semibold text-zinc-400">Max Stream Quality</label>
                  <select
                    value={newPlanForm.max_stream_quality}
                    onChange={(e) => setNewPlanForm({ ...newPlanForm, max_stream_quality: e.target.value })}
                    className="w-full mt-1 px-3 py-2 rounded-xl bg-zinc-100 dark:bg-surface-800 text-sm text-zinc-900 dark:text-white"
                  >
                    <option value="480p">480p SD</option>
                    <option value="720p">720p HD</option>
                    <option value="1080p">1080p Full HD</option>
                    <option value="4K">4K Ultra HD</option>
                  </select>
                </div>
                <div>
                  <label className="text-xs font-semibold text-zinc-400">Daily Base Price (UGX)</label>
                  <input
                    type="number"
                    min="0"
                    value={newPlanForm.daily_base_price_ugx}
                    onChange={(e) => setNewPlanForm({ ...newPlanForm, daily_base_price_ugx: e.target.value })}
                    className="w-full mt-1 px-3 py-2 rounded-xl bg-zinc-100 dark:bg-surface-800 text-sm text-zinc-900 dark:text-white"
                  />
                </div>
                <div>
                  <label className="text-xs font-semibold text-zinc-400">Daily Base Price (USD)</label>
                  <input
                    type="number"
                    min="0"
                    step="0.01"
                    value={newPlanForm.daily_base_price_usd}
                    onChange={(e) => setNewPlanForm({ ...newPlanForm, daily_base_price_usd: e.target.value })}
                    className="w-full mt-1 px-3 py-2 rounded-xl bg-zinc-100 dark:bg-surface-800 text-sm text-zinc-900 dark:text-white"
                  />
                </div>
                <div>
                  <label className="text-xs font-semibold text-zinc-400">Household Profiles (max_profiles)</label>
                  <input
                    type="number"
                    min="1"
                    max="10"
                    value={newPlanForm.max_profiles}
                    onChange={(e) =>
                      setNewPlanForm({
                        ...newPlanForm,
                        max_profiles: Number(e.target.value),
                        can_manage_household_profiles: Number(e.target.value) > 1,
                      })
                    }
                    className="w-full mt-1 px-3 py-2 rounded-xl bg-zinc-100 dark:bg-surface-800 text-sm text-zinc-900 dark:text-white"
                  />
                </div>
              </div>
              <input
                type="text"
                value={newPlanForm.description}
                onChange={(e) => setNewPlanForm({ ...newPlanForm, description: e.target.value })}
                placeholder="Target audience & package description"
                className="w-full px-3 py-2 rounded-xl bg-zinc-100 dark:bg-surface-800 text-sm text-zinc-900 dark:text-white"
              />
              <div className="flex justify-end gap-2">
                <button
                  type="button"
                  onClick={() => setShowCreatePlanModal(false)}
                  className="px-4 py-2 rounded-xl border border-zinc-300 dark:border-surface-700 text-xs font-bold"
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  disabled={creatingPlan}
                  className="px-5 py-2 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white text-xs font-bold"
                >
                  {creatingPlan ? 'Creating...' : 'Create Package'}
                </button>
              </div>
            </form>
          )}

          {/* Dynamic Promotional Free Access Quick Control (No App Release Required) */}
          <div className="p-5 rounded-2xl bg-gradient-to-r from-purple-900/30 via-indigo-900/20 to-emerald-900/20 border border-purple-500/30 space-y-4">
            <div className="flex flex-wrap items-center justify-between gap-3">
              <div>
                <h3 className="text-base font-bold text-zinc-900 dark:text-white flex items-center gap-2">
                  <Gift size={18} className="text-purple-400" />
                  Dynamic Package Free Promotion (Zero App Release Required)
                </h3>
                <p className="text-xs text-zinc-600 dark:text-zinc-300 mt-0.5">
                  Instantly make Silver, Gold, or Diamond free for a promotional period across the live mobile app.
                </p>
              </div>
              {globalPolicy?.free_access_enabled && (
                <button
                  type="button"
                  disabled={quickFreePromo.submitting}
                  onClick={() => handleLaunchQuickFreePromo(globalPolicy.effective_tier_code || 'GOLD', 1, false)}
                  className="px-3.5 py-2 rounded-xl bg-red-600 hover:bg-red-500 text-white text-xs font-bold"
                >
                  End Active Free Promo ({globalPolicy.effective_tier_code})
                </button>
              )}
            </div>
            <div className="grid grid-cols-1 md:grid-cols-4 gap-3">
              <select
                value={quickFreePromo.tier_code}
                onChange={e => setQuickFreePromo(p => ({ ...p, tier_code: e.target.value }))}
                className="px-3 py-2 rounded-xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 text-xs font-bold"
              >
                {((plansCatalog?.plans || []).filter((pl: any) => String(pl.code).toUpperCase() !== 'FREE').length > 0
                  ? (plansCatalog?.plans || []).filter((pl: any) => String(pl.code).toUpperCase() !== 'FREE')
                  : [
                      { code: 'SILVER', name: 'Silver' },
                      { code: 'GOLD', name: 'Gold' },
                      { code: 'DIAMOND', name: 'Diamond' },
                      { code: 'FAMILY', name: 'Family' },
                    ]
                ).map((pl: any) => (
                  <option key={pl.code} value={String(pl.code).toUpperCase()}>
                    {pl.name} Package ({String(pl.code).toUpperCase()})
                  </option>
                ))}
              </select>
              <select
                value={quickFreePromo.duration_days}
                onChange={e => setQuickFreePromo(p => ({ ...p, duration_days: Number(e.target.value) }))}
                className="px-3 py-2 rounded-xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 text-xs font-bold"
              >
                <option value={3}>3 Days Promo</option>
                <option value={7}>7 Days Promo</option>
                <option value={14}>14 Days Promo</option>
                <option value={30}>30 Days Promo</option>
              </select>
              <input
                type="text"
                value={quickFreePromo.banner_message}
                onChange={e => setQuickFreePromo(p => ({ ...p, banner_message: e.target.value }))}
                placeholder="Promotional banner message shown in app"
                className="px-3 py-2 rounded-xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 text-xs"
              />
              <button
                type="button"
                disabled={quickFreePromo.submitting}
                onClick={() => handleLaunchQuickFreePromo(quickFreePromo.tier_code, quickFreePromo.duration_days, true)}
                className="px-4 py-2 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white text-xs font-bold transition disabled:opacity-50"
              >
                {quickFreePromo.submitting ? 'Applying...' : `Make ${quickFreePromo.tier_code} Free Now`}
              </button>
            </div>
          </div>

          <div className="grid grid-cols-1 lg:grid-cols-3 gap-6">
            {(plansCatalog?.plans || []).map((plan: any) => {
              const ent = plan.entitlements || {}
              const ugxPricing = plan.pricing_by_currency?.UGX || {}
              const usdPricing = plan.pricing_by_currency?.USD || {}
              return (
                <div
                  key={plan.tier_id}
                  className="p-6 rounded-2xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 flex flex-col justify-between"
                >
                  <div>
                    <div className="flex items-center justify-between">
                      <span className="px-3 py-1 rounded-lg text-xs font-bold bg-purple-500/15 text-purple-400 border border-purple-500/30">
                        {plan.code}
                      </span>
                      <span
                        className={`text-xs font-bold px-2.5 py-1 rounded-full ${
                          plan.is_active
                            ? 'bg-emerald-500/15 text-emerald-400'
                            : 'bg-zinc-500/15 text-zinc-400'
                        }`}
                      >
                        {plan.is_active ? 'ACTIVE' : 'DISABLED'}
                      </span>
                    </div>
                    <h3 className="text-xl font-bold text-zinc-900 dark:text-white mt-3">
                      {plan.name} Package
                    </h3>
                    <p className="text-xs text-zinc-500 dark:text-zinc-400 mt-1">
                      {plan.description}
                    </p>

                    {/* Daily Base & Calculated Period Table */}
                    <div className="mt-4 p-3 rounded-xl bg-zinc-50 dark:bg-surface-800/60 space-y-1.5 text-xs">
                      <div className="flex justify-between font-bold text-zinc-900 dark:text-white">
                        <span>Daily Base (D):</span>
                        <span>
                          UGX {Number(plan.daily_base_price_ugx).toLocaleString()} | $
                          {plan.daily_base_price_usd}
                        </span>
                      </div>
                      <div className="flex justify-between text-zinc-500">
                        <span>Weekly (-5%):</span>
                        <span>
                          {ugxPricing.weekly?.formatted_amount} | {usdPricing.weekly?.formatted_amount}
                        </span>
                      </div>
                      <div className="flex justify-between text-zinc-500">
                        <span>Monthly (-7%):</span>
                        <span>
                          {ugxPricing.monthly?.formatted_amount} | {usdPricing.monthly?.formatted_amount}
                        </span>
                      </div>
                      <div className="flex justify-between text-zinc-500">
                        <span>Yearly (-10%):</span>
                        <span>
                          {ugxPricing.yearly?.formatted_amount} | {usdPricing.yearly?.formatted_amount}
                        </span>
                      </div>
                    </div>

                    {/* Structured Entitlements Summary */}
                    <div className="mt-4 space-y-1.5 text-xs text-zinc-600 dark:text-zinc-300">
                      <div>• Max Stream Quality: <strong>{ent.max_stream_quality}</strong></div>
                      <div>• Concurrent Streams: <strong>{ent.max_concurrent_streams}</strong></div>
                      <div>• Registered Devices: <strong>{ent.max_registered_devices}</strong></div>
                      <div>• User Profiles: <strong>{ent.max_profiles}</strong></div>
                      <div>
                        • Offline Downloads:{' '}
                        <strong>
                          {ent.can_download
                            ? `${ent.max_active_downloads} (${ent.max_download_quality})`
                            : 'Disabled'}
                        </strong>
                      </div>
                      <div>
                        • Premium Movies/Series:{' '}
                        <strong>{ent.can_watch_premium_movies ? 'Included' : 'Standard Only'}</strong>
                      </div>
                      <div>
                        • Premium Live Sports:{' '}
                        <strong>{ent.can_watch_premium_sports ? 'Included' : 'Selected Only'}</strong>
                      </div>
                      <div>
                        • Movie DNA & Advanced AI:{' '}
                        <strong>{ent.can_use_movie_dna ? 'Enabled' : 'Basic'}</strong>
                      </div>
                    </div>
                  </div>

                  <div className="mt-5 space-y-2">
                    <button
                      onClick={() => setEditingPlan(JSON.parse(JSON.stringify(plan)))}
                      className="w-full py-2.5 rounded-xl bg-purple-600 hover:bg-purple-500 text-white text-xs font-bold transition"
                    >
                      Configure Package & Entitlements
                    </button>
                    <div className="grid grid-cols-2 gap-2">
                      <button
                        type="button"
                        onClick={() => handleLaunchQuickFreePromo(plan.code, 7, true)}
                        className="py-2 rounded-xl bg-emerald-600/15 hover:bg-emerald-600/25 text-emerald-500 border border-emerald-500/30 text-[11px] font-bold transition"
                      >
                        Free 7d Promo
                      </button>
                      <button
                        type="button"
                        onClick={() => handleTogglePlanStatus(plan)}
                        className={`py-2 rounded-xl text-[11px] font-bold border transition ${
                          plan.is_active
                            ? 'bg-amber-500/15 hover:bg-amber-500/25 text-amber-500 border-amber-500/30'
                            : 'bg-blue-500/15 hover:bg-blue-500/25 text-blue-400 border-blue-500/30'
                        }`}
                      >
                        {plan.is_active ? 'Suspend Package' : 'Activate Package'}
                      </button>
                    </div>
                  </div>
                </div>
              )
            })}
          </div>

          {/* Modal / Drawer for Editing a Package's Prices & Entitlements */}
          {editingPlan && (
            <div className="p-6 rounded-2xl bg-white dark:bg-surface-900 border-2 border-purple-500 space-y-5">
              <div className="flex items-center justify-between">
                <h3 className="text-lg font-bold text-zinc-900 dark:text-white">
                  Edit {editingPlan.name} ({editingPlan.code}) Package & Entitlements
                </h3>
                <button
                  onClick={() => setEditingPlan(null)}
                  className="text-xs text-zinc-400 hover:text-white"
                >
                  Close
                </button>
              </div>

              <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
                <div>
                  <label className="text-xs font-semibold text-zinc-400">Daily Base Price (UGX)</label>
                  <input
                    type="number"
                    step="1"
                    value={editingPlan.daily_base_price_ugx}
                    onChange={(e) =>
                      setEditingPlan({ ...editingPlan, daily_base_price_ugx: e.target.value })
                    }
                    className="w-full mt-1 px-3 py-2 rounded-xl bg-zinc-100 dark:bg-surface-800 text-sm text-zinc-900 dark:text-white"
                  />
                </div>
                <div>
                  <label className="text-xs font-semibold text-zinc-400">Daily Base Price (USD)</label>
                  <input
                    type="number"
                    step="0.01"
                    value={editingPlan.daily_base_price_usd}
                    onChange={(e) =>
                      setEditingPlan({ ...editingPlan, daily_base_price_usd: e.target.value })
                    }
                    className="w-full mt-1 px-3 py-2 rounded-xl bg-zinc-100 dark:bg-surface-800 text-sm text-zinc-900 dark:text-white"
                  />
                </div>
                <div>
                  <label className="text-xs font-semibold text-zinc-400">Max Stream Quality</label>
                  <select
                    value={editingPlan.entitlements.max_stream_quality}
                    onChange={(e) =>
                      setEditingPlan({
                        ...editingPlan,
                        entitlements: {
                          ...editingPlan.entitlements,
                          max_stream_quality: e.target.value,
                        },
                      })
                    }
                    className="w-full mt-1 px-3 py-2 rounded-xl bg-zinc-100 dark:bg-surface-800 text-sm text-zinc-900 dark:text-white"
                  >
                    <option value="480p">480p SD</option>
                    <option value="720p">720p HD</option>
                    <option value="1080p">1080p Full HD</option>
                    <option value="4K">4K UHD</option>
                  </select>
                </div>
                <div>
                  <label className="text-xs font-semibold text-zinc-400">Concurrent Streams</label>
                  <input
                    type="number"
                    value={editingPlan.entitlements.max_concurrent_streams}
                    onChange={(e) =>
                      setEditingPlan({
                        ...editingPlan,
                        entitlements: {
                          ...editingPlan.entitlements,
                          max_concurrent_streams: Number(e.target.value),
                        },
                      })
                    }
                    className="w-full mt-1 px-3 py-2 rounded-xl bg-zinc-100 dark:bg-surface-800 text-sm text-zinc-900 dark:text-white"
                  />
                </div>
                <div>
                  <label className="text-xs font-semibold text-zinc-400">Max Registered Devices</label>
                  <input
                    type="number"
                    value={editingPlan.entitlements.max_registered_devices}
                    onChange={(e) =>
                      setEditingPlan({
                        ...editingPlan,
                        entitlements: {
                          ...editingPlan.entitlements,
                          max_registered_devices: Number(e.target.value),
                        },
                      })
                    }
                    className="w-full mt-1 px-3 py-2 rounded-xl bg-zinc-100 dark:bg-surface-800 text-sm text-zinc-900 dark:text-white"
                  />
                </div>
                <div>
                  <label className="text-xs font-semibold text-zinc-400">Max Active Offline Downloads</label>
                  <input
                    type="number"
                    value={editingPlan.entitlements.max_active_downloads}
                    onChange={(e) =>
                      setEditingPlan({
                        ...editingPlan,
                        entitlements: {
                          ...editingPlan.entitlements,
                          max_active_downloads: Number(e.target.value),
                          can_download: Number(e.target.value) > 0,
                        },
                      })
                    }
                    className="w-full mt-1 px-3 py-2 rounded-xl bg-zinc-100 dark:bg-surface-800 text-sm text-zinc-900 dark:text-white"
                  />
                </div>
                <div>
                  <label className="text-xs font-semibold text-zinc-400">Max Household Profiles</label>
                  <input
                    type="number"
                    min="1"
                    max="10"
                    value={editingPlan.entitlements.max_profiles ?? 1}
                    onChange={(e) =>
                      setEditingPlan({
                        ...editingPlan,
                        entitlements: {
                          ...editingPlan.entitlements,
                          max_profiles: Number(e.target.value),
                          can_manage_household_profiles: Number(e.target.value) > 1,
                        },
                      })
                    }
                    className="w-full mt-1 px-3 py-2 rounded-xl bg-zinc-100 dark:bg-surface-800 text-sm text-zinc-900 dark:text-white"
                  />
                </div>
              </div>

              {/* Boolean Feature Entitlement Toggles */}
              <div className="grid grid-cols-2 md:grid-cols-4 gap-3 pt-2">
                {[
                  ['can_watch_limited_catalog', 'Limited Catalog (Free)'],
                  ['can_watch_standard_movies', 'Standard Movies'],
                  ['can_watch_premium_movies', 'Premium Movies'],
                  ['can_watch_standard_series', 'Standard Series'],
                  ['can_watch_premium_series', 'Premium Series'],
                  ['can_watch_live_sports', 'Live Sports'],
                  ['can_watch_premium_sports', 'Premium Sports'],
                  ['can_download', 'Offline Downloads'],
                  ['can_use_advanced_ai', 'Advanced AI'],
                  ['can_use_movie_dna', 'Movie DNA Hub'],
                  ['can_access_early_releases', 'Early Releases'],
                  ['can_manage_household_profiles', 'Multiple Household Profiles'],
                  ['ads_enabled', 'Show Advertisements'],
                ].map(([fieldKey, label]) => (
                  <label
                    key={fieldKey}
                    className="flex items-center gap-2 p-2.5 rounded-xl bg-zinc-50 dark:bg-surface-800 text-xs cursor-pointer"
                  >
                    <input
                      type="checkbox"
                      checked={Boolean(editingPlan.entitlements[fieldKey])}
                      onChange={(e) =>
                        setEditingPlan({
                          ...editingPlan,
                          entitlements: {
                            ...editingPlan.entitlements,
                            [fieldKey]: e.target.checked,
                          },
                        })
                      }
                    />
                    <span className="text-zinc-800 dark:text-zinc-200 font-medium">{label}</span>
                  </label>
                ))}
              </div>

              <div className="flex justify-end gap-3">
                <button
                  onClick={() => setEditingPlan(null)}
                  className="px-4 py-2 rounded-xl border border-zinc-300 dark:border-surface-700 text-xs font-bold"
                >
                  Cancel
                </button>
                <button
                  onClick={handleSavePlan}
                  className="px-5 py-2 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white text-xs font-bold"
                >
                  Save Package & Entitlements
                </button>
              </div>
            </div>
          )}
        </div>
      )}

      {/* TAB 3: PRICING FORMULAS & PERIOD DISCOUNT MULTIPLIERS */}
      {activeTab === 'pricing' && (
        <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
          <form
            onSubmit={handleSaveMultipliers}
            className="p-6 rounded-2xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 space-y-4"
          >
            <h3 className="text-base font-bold text-zinc-900 dark:text-white">
              Billing Period Discount Multipliers
            </h3>
            <p className="text-xs text-zinc-500">
              Formulas: Daily = D × 1 × M₁, Weekly = D × 7 × M₇, Monthly = D × 30 × M₃₀, Yearly = D × 365 × M₃₆₅.
            </p>
            <div className="grid grid-cols-2 gap-4">
              <div>
                <label className="text-xs font-semibold text-zinc-400">Daily Multiplier (Default 1.0000)</label>
                <input
                  type="number"
                  step="0.0001"
                  value={multipliersForm.daily_multiplier}
                  onChange={(e) =>
                    setMultipliersForm({ ...multipliersForm, daily_multiplier: e.target.value })
                  }
                  className="w-full mt-1 px-3 py-2 rounded-xl bg-zinc-100 dark:bg-surface-800 text-sm text-zinc-900 dark:text-white"
                />
              </div>
              <div>
                <label className="text-xs font-semibold text-zinc-400">Weekly Multiplier (Default 0.9500 = 5% off)</label>
                <input
                  type="number"
                  step="0.0001"
                  value={multipliersForm.weekly_multiplier}
                  onChange={(e) =>
                    setMultipliersForm({ ...multipliersForm, weekly_multiplier: e.target.value })
                  }
                  className="w-full mt-1 px-3 py-2 rounded-xl bg-zinc-100 dark:bg-surface-800 text-sm text-zinc-900 dark:text-white"
                />
              </div>
              <div>
                <label className="text-xs font-semibold text-zinc-400">Monthly Multiplier (Default 0.9300 = 7% off)</label>
                <input
                  type="number"
                  step="0.0001"
                  value={multipliersForm.monthly_multiplier}
                  onChange={(e) =>
                    setMultipliersForm({ ...multipliersForm, monthly_multiplier: e.target.value })
                  }
                  className="w-full mt-1 px-3 py-2 rounded-xl bg-zinc-100 dark:bg-surface-800 text-sm text-zinc-900 dark:text-white"
                />
              </div>
              <div>
                <label className="text-xs font-semibold text-zinc-400">Yearly Multiplier (Default 0.9000 = 10% off)</label>
                <input
                  type="number"
                  step="0.0001"
                  value={multipliersForm.yearly_multiplier}
                  onChange={(e) =>
                    setMultipliersForm({ ...multipliersForm, yearly_multiplier: e.target.value })
                  }
                  className="w-full mt-1 px-3 py-2 rounded-xl bg-zinc-100 dark:bg-surface-800 text-sm text-zinc-900 dark:text-white"
                />
              </div>
              <div>
                <label className="text-xs font-semibold text-zinc-400">USD to UGX Exchange Rate</label>
                <input
                  type="number"
                  step="1"
                  value={multipliersForm.usd_to_ugx_rate}
                  onChange={(e) =>
                    setMultipliersForm({ ...multipliersForm, usd_to_ugx_rate: e.target.value })
                  }
                  className="w-full mt-1 px-3 py-2 rounded-xl bg-zinc-100 dark:bg-surface-800 text-sm text-zinc-900 dark:text-white"
                />
              </div>
              <div>
                <label className="text-xs font-semibold text-zinc-400">Grace Period (Days)</label>
                <input
                  type="number"
                  value={multipliersForm.grace_period_days}
                  onChange={(e) =>
                    setMultipliersForm({
                      ...multipliersForm,
                      grace_period_days: Number(e.target.value),
                    })
                  }
                  className="w-full mt-1 px-3 py-2 rounded-xl bg-zinc-100 dark:bg-surface-800 text-sm text-zinc-900 dark:text-white"
                />
              </div>
            </div>
            <button
              type="submit"
              className="px-5 py-2.5 rounded-xl bg-purple-600 hover:bg-purple-500 text-white text-xs font-bold"
            >
              Save Multipliers & Billing Rules
            </button>
          </form>

          {/* Live Formula Calculator Preview */}
          <div className="p-6 rounded-2xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 space-y-4">
            <h3 className="text-base font-bold text-zinc-900 dark:text-white">
              Live Pricing Formula Calculator Preview
            </h3>
            <div>
              <label className="text-xs font-semibold text-zinc-400">
                Test Daily Base Price D (UGX) — Default Silver = 1,000 UGX/day
              </label>
              <input
                type="number"
                value={previewDailyUgx}
                onChange={(e) => setPreviewDailyUgx(Number(e.target.value) || 0)}
                className="w-full mt-1 px-3 py-2 rounded-xl bg-zinc-100 dark:bg-surface-800 text-sm text-zinc-900 dark:text-white"
              />
            </div>

            <div className="space-y-2 text-xs">
              {[
                { label: 'Daily (D × 1)', days: 1, mult: Number(multipliersForm.daily_multiplier) },
                { label: 'Weekly (D × 7 × M₇)', days: 7, mult: Number(multipliersForm.weekly_multiplier) },
                { label: 'Monthly (D × 30 × M₃₀)', days: 30, mult: Number(multipliersForm.monthly_multiplier) },
                { label: 'Yearly (D × 365 × M₃₆₅)', days: 365, mult: Number(multipliersForm.yearly_multiplier) },
              ].map((row) => {
                const raw = previewDailyUgx * row.days
                const finalP = Math.round(raw * row.mult)
                return (
                  <div
                    key={row.label}
                    className="flex items-center justify-between p-3 rounded-xl bg-zinc-50 dark:bg-surface-800"
                  >
                    <span className="font-semibold text-zinc-700 dark:text-zinc-200">
                      {row.label} (×{row.mult})
                    </span>
                    <span className="font-bold text-emerald-400">
                      UGX {finalP.toLocaleString()}
                    </span>
                  </div>
                )
              })}
            </div>
          </div>
        </div>
      )}

      {/* TAB 4: SUBSCRIBERS */}
      {activeTab === 'subscribers' && (
        <div className="p-6 rounded-2xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800">
          <h3 className="text-base font-bold text-zinc-900 dark:text-white mb-4">
            Subscriber Lifecycle Management ({subscribers.length})
          </h3>
          <div className="overflow-x-auto">
            <table className="w-full text-left text-xs">
              <thead>
                <tr className="border-b border-zinc-200 dark:border-surface-800 text-zinc-400">
                  <th className="py-2.5 px-3">Subscriber</th>
                  <th className="py-2.5 px-3">Package</th>
                  <th className="py-2.5 px-3">Period</th>
                  <th className="py-2.5 px-3">Amount</th>
                  <th className="py-2.5 px-3">Status</th>
                  <th className="py-2.5 px-3">Renews / Ends</th>
                  <th className="py-2.5 px-3">Actions</th>
                </tr>
              </thead>
              <tbody>
                {subscribers.map((s) => (
                  <tr
                    key={s.id}
                    className="border-b border-zinc-100 dark:border-surface-800/50 text-zinc-800 dark:text-zinc-200"
                  >
                    <td className="py-2.5 px-3">
                      <div className="font-bold">{s.user_name}</div>
                      <div className="text-zinc-400">{s.user_email}</div>
                    </td>
                    <td className="py-2.5 px-3 font-bold text-purple-400">{s.plan_code}</td>
                    <td className="py-2.5 px-3 uppercase">{s.billing_period}</td>
                    <td className="py-2.5 px-3 font-semibold">{s.formatted_amount}</td>
                    <td className="py-2.5 px-3">
                      <span className="px-2 py-0.5 rounded-full bg-emerald-500/15 text-emerald-400 font-bold">
                        {s.status}
                      </span>
                    </td>
                    <td className="py-2.5 px-3 text-zinc-400">
                      {s.ends_at ? new Date(s.ends_at).toLocaleDateString() : 'N/A'}
                    </td>
                    <td className="py-2.5 px-3 space-x-2">
                      <button
                        onClick={async () => {
                          await api.post(`/admin/subscriptions/subscribers/${s.id}/action`, {
                            action: 'extend',
                            extend_days: 30,
                            reason: 'Extended 30 days by administrator',
                          })
                          showNotice('success', 'Extended subscription by 30 days')
                          loadAll()
                        }}
                        className="px-2.5 py-1 rounded-lg bg-emerald-600/20 text-emerald-400 font-bold"
                      >
                        +30d
                      </button>
                      <button
                        onClick={async () => {
                          await api.post(`/admin/subscriptions/subscribers/${s.id}/action`, {
                            action: s.status === 'active' ? 'suspend' : 'activate',
                            reason: 'Status toggled by administrator',
                          })
                          showNotice('success', 'Updated subscriber status')
                          loadAll()
                        }}
                        className="px-2.5 py-1 rounded-lg bg-amber-600/20 text-amber-400 font-bold"
                      >
                        {s.status === 'active' ? 'Suspend' : 'Activate'}
                      </button>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>
      )}

      {/* TAB 5: COMPLIMENTARY & GROUP-BASED ACCESS */}
      {activeTab === 'access' && (
        <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
          {/* Individual Complimentary Access Grant */}
          <div className="p-6 rounded-2xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 space-y-4">
            <h3 className="text-base font-bold text-zinc-900 dark:text-white">
              Grant Individual Complimentary Access
            </h3>
            <form onSubmit={handleGrantComplimentary} className="space-y-3">
              <input
                type="text"
                required
                placeholder="User Email or UUID (e.g. viewer@gmail.com)"
                value={grantForm.user_identifier}
                onChange={(e) => setGrantForm({ ...grantForm, user_identifier: e.target.value })}
                className="w-full px-3 py-2 rounded-xl bg-zinc-100 dark:bg-surface-800 text-xs text-zinc-900 dark:text-white"
              />
              <div className="grid grid-cols-2 gap-3">
                <select
                  value={grantForm.tier_code}
                  onChange={(e) => setGrantForm({ ...grantForm, tier_code: e.target.value })}
                  className="px-3 py-2 rounded-xl bg-zinc-100 dark:bg-surface-800 text-xs text-zinc-900 dark:text-white"
                >
                  <option value="SILVER">SILVER Tier</option>
                  <option value="GOLD">GOLD Tier</option>
                  <option value="DIAMOND">DIAMOND Tier</option>
                </select>
                <input
                  type="number"
                  placeholder="Duration Days (e.g. 30)"
                  value={grantForm.duration_days}
                  onChange={(e) =>
                    setGrantForm({ ...grantForm, duration_days: Number(e.target.value) })
                  }
                  className="px-3 py-2 rounded-xl bg-zinc-100 dark:bg-surface-800 text-xs text-zinc-900 dark:text-white"
                />
              </div>
              <input
                type="text"
                required
                placeholder="Mandatory audit reason (e.g. VIP Press Reviewer / Support Compensation)"
                value={grantForm.reason}
                onChange={(e) => setGrantForm({ ...grantForm, reason: e.target.value })}
                className="w-full px-3 py-2 rounded-xl bg-zinc-100 dark:bg-surface-800 text-xs text-zinc-900 dark:text-white"
              />
              <button
                type="submit"
                className="px-4 py-2 rounded-xl bg-purple-600 text-white text-xs font-bold"
              >
                Grant Free Access
              </button>
            </form>

            <div className="space-y-2 pt-3">
              <div className="text-xs font-bold text-zinc-400">Active Complimentary Grants</div>
              {compGrants.map((g) => (
                <div
                  key={g.id}
                  className="flex items-center justify-between p-3 rounded-xl bg-zinc-50 dark:bg-surface-800 text-xs"
                >
                  <div>
                    <div className="font-bold text-zinc-900 dark:text-white">
                      {g.user_email} • <span className="text-purple-400">{g.tier_code}</span>
                    </div>
                    <div className="text-zinc-400">{g.reason}</div>
                  </div>
                  {g.is_active && (
                    <button
                      onClick={async () => {
                        await api.delete(`/admin/subscriptions/complimentary-grants/${g.id}`)
                        showNotice('success', 'Complimentary grant revoked')
                        loadAll()
                      }}
                      className="text-red-400 hover:underline font-bold"
                    >
                      Revoke
                    </button>
                  )}
                </div>
              ))}
            </div>
          </div>

          {/* Group-Based Access Management */}
          <div className="p-6 rounded-2xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 space-y-4">
            <h3 className="text-base font-bold text-zinc-900 dark:text-white">
              Group-Based Free Access Segments
            </h3>
            <div className="grid grid-cols-2 gap-2">
              {accessGroups.map((ag) => (
                <div
                  key={ag.id}
                  className="p-3 rounded-xl bg-zinc-50 dark:bg-surface-800 border border-zinc-200 dark:border-surface-700 text-xs"
                >
                  <div className="font-bold text-zinc-900 dark:text-white">{ag.name}</div>
                  <div className="text-purple-400 font-semibold">
                    Tier: {ag.tier_code} • {ag.member_count} members
                  </div>
                </div>
              ))}
            </div>

            <form onSubmit={handleAddGroupMember} className="space-y-3 pt-2">
              <div className="text-xs font-bold text-zinc-400">Assign User to Access Group</div>
              <select
                value={groupMemberForm.group_id}
                onChange={(e) =>
                  setGroupMemberForm({ ...groupMemberForm, group_id: e.target.value })
                }
                className="w-full px-3 py-2 rounded-xl bg-zinc-100 dark:bg-surface-800 text-xs text-zinc-900 dark:text-white"
              >
                {accessGroups.map((ag) => (
                  <option key={ag.id} value={ag.id}>
                    {ag.name} ({ag.tier_code})
                  </option>
                ))}
              </select>
              <input
                type="text"
                required
                placeholder="User Email or UUID"
                value={groupMemberForm.user_identifier}
                onChange={(e) =>
                  setGroupMemberForm({ ...groupMemberForm, user_identifier: e.target.value })
                }
                className="w-full px-3 py-2 rounded-xl bg-zinc-100 dark:bg-surface-800 text-xs text-zinc-900 dark:text-white"
              />
              <button
                type="submit"
                className="px-4 py-2 rounded-xl bg-emerald-600 text-white text-xs font-bold"
              >
                Add User to Group
              </button>
            </form>
          </div>
        </div>
      )}

      {/* TAB 6: GLOBAL FREE-ACCESS MODE */}
      {activeTab === 'global_free' && (
        <form
          onSubmit={handleSaveGlobalFreeMode}
          className="p-6 rounded-2xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 space-y-4 max-w-3xl"
        >
          <div className="flex items-center gap-3">
            <Globe className="w-6 h-6 text-emerald-400" />
            <div>
              <h3 className="text-lg font-bold text-zinc-900 dark:text-white">
                Platform-Wide Global Free-Access Mode
              </h3>
              <p className="text-xs text-zinc-500">
                Allows designated user segments to watch content without a paid subscription while preserving existing higher-tier paid subscriber entitlements.
              </p>
            </div>
          </div>

          <div className="p-4 rounded-xl bg-amber-500/10 border border-amber-500/30 text-xs text-amber-300 flex items-start gap-3">
            <AlertTriangle className="w-5 h-5 shrink-0 mt-0.5" />
            <div>
              <strong>Financial & Billing Safeguard Warning:</strong> Enabling Global Free-Access Mode grants temporary complimentary streaming across the platform. Existing Diamond and Gold subscribers keep their full download and multi-screen privileges.
            </div>
          </div>

          <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
            <label className="flex items-center gap-3 p-3 rounded-xl bg-zinc-50 dark:bg-surface-800 text-xs font-bold cursor-pointer">
              <input
                type="checkbox"
                checked={globalFreeForm.free_access_enabled}
                onChange={(e) =>
                  setGlobalFreeForm({
                    ...globalFreeForm,
                    free_access_enabled: e.target.checked,
                  })
                }
              />
              <span>Enable Global Free-Access Mode Now</span>
            </label>

            <div>
              <label className="text-xs font-semibold text-zinc-400">Granted Effective Package Tier</label>
              <select
                value={globalFreeForm.effective_tier_code}
                onChange={(e) =>
                  setGlobalFreeForm({ ...globalFreeForm, effective_tier_code: e.target.value })
                }
                className="w-full mt-1 px-3 py-2 rounded-xl bg-zinc-100 dark:bg-surface-800 text-xs text-zinc-900 dark:text-white"
              >
                <option value="SILVER">SILVER</option>
                <option value="GOLD">GOLD</option>
                <option value="DIAMOND">DIAMOND</option>
              </select>
            </div>
          </div>

          <div>
            <label className="text-xs font-semibold text-zinc-400">Banner Message Shown in App</label>
            <input
              type="text"
              value={globalFreeForm.banner_message}
              onChange={(e) =>
                setGlobalFreeForm({ ...globalFreeForm, banner_message: e.target.value })
              }
              className="w-full mt-1 px-3 py-2 rounded-xl bg-zinc-100 dark:bg-surface-800 text-xs text-zinc-900 dark:text-white"
            />
          </div>

          <div>
            <label className="text-xs font-semibold text-zinc-400">Mandatory Audit Reason</label>
            <input
              type="text"
              required
              placeholder="e.g. Weekend Promotional Free Streaming Campaign"
              value={globalFreeForm.reason}
              onChange={(e) => setGlobalFreeForm({ ...globalFreeForm, reason: e.target.value })}
              className="w-full mt-1 px-3 py-2 rounded-xl bg-zinc-100 dark:bg-surface-800 text-xs text-zinc-900 dark:text-white"
            />
          </div>

          <label className="flex items-center gap-2 text-xs text-zinc-400 cursor-pointer">
            <input
              type="checkbox"
              checked={globalFreeForm.confirm_activation}
              onChange={(e) =>
                setGlobalFreeForm({ ...globalFreeForm, confirm_activation: e.target.checked })
              }
            />
            <span>
              I confirm the billing and entitlement impact of updating Global Free-Access Mode.
            </span>
          </label>

          <button
            type="submit"
            className="px-5 py-2.5 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white text-xs font-bold"
          >
            Save Global Free-Access Policy
          </button>
        </form>
      )}

      {/* TAB 7: PAYMENTS, INVOICES & REFUNDS */}
      {activeTab === 'payments' && (
        <div className="space-y-6">
          {/* Refund Requests Queue */}
          <div className="p-6 rounded-2xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800">
            <h3 className="text-base font-bold text-zinc-900 dark:text-white mb-3">
              Customer Refund Requests ({refunds.length})
            </h3>
            {refunds.length === 0 ? (
              <p className="text-xs text-zinc-500">No refund requests pending review.</p>
            ) : (
              <div className="space-y-2">
                {refunds.map((r) => (
                  <div
                    key={r.id}
                    className="flex flex-col md:flex-row md:items-center justify-between p-3 rounded-xl bg-zinc-50 dark:bg-surface-800 text-xs gap-3"
                  >
                    <div>
                      <div className="font-bold text-zinc-900 dark:text-white">
                        {r.user_email} • {r.formatted_amount} ({r.tx_ref})
                      </div>
                      <div className="text-zinc-400">Reason: {r.reason}</div>
                    </div>
                    <div className="flex items-center gap-2">
                      <span className="px-2.5 py-1 rounded-full bg-purple-500/15 text-purple-400 font-bold uppercase">
                        {r.status}
                      </span>
                      {r.status === 'requested' && (
                        <>
                          <button
                            onClick={async () => {
                              await api.post(`/admin/subscriptions/refunds/${r.id}/process`, {
                                action: 'approve',
                                admin_notes: 'Approved via Admin Control Center',
                                revoke_subscription: true,
                              })
                              showNotice('success', 'Refund approved and subscription revoked')
                              loadAll()
                            }}
                            className="px-3 py-1 rounded-lg bg-emerald-600 text-white font-bold"
                          >
                            Approve Refund
                          </button>
                          <button
                            onClick={async () => {
                              await api.post(`/admin/subscriptions/refunds/${r.id}/process`, {
                                action: 'reject',
                                admin_notes: 'Declined after review',
                                revoke_subscription: false,
                              })
                              showNotice('success', 'Refund request rejected')
                              loadAll()
                            }}
                            className="px-3 py-1 rounded-lg bg-red-600 text-white font-bold"
                          >
                            Reject
                          </button>
                        </>
                      )}
                    </div>
                  </div>
                ))}
              </div>
            )}
          </div>

          {/* Payment Transactions Table */}
          <div className="p-6 rounded-2xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800">
            <h3 className="text-base font-bold text-zinc-900 dark:text-white mb-3">
              Payment Transactions Ledger ({payments.length})
            </h3>
            <div className="overflow-x-auto">
              <table className="w-full text-left text-xs">
                <thead>
                  <tr className="border-b border-zinc-200 dark:border-surface-800 text-zinc-400">
                    <th className="py-2 px-3">Reference</th>
                    <th className="py-2 px-3">Customer</th>
                    <th className="py-2 px-3">Package</th>
                    <th className="py-2 px-3">Amount</th>
                    <th className="py-2 px-3">Method</th>
                    <th className="py-2 px-3">Status</th>
                    <th className="py-2 px-3">Date</th>
                  </tr>
                </thead>
                <tbody>
                  {payments.map((p, idx) => (
                    <tr
                      key={idx}
                      className="border-b border-zinc-100 dark:border-surface-800/50 text-zinc-800 dark:text-zinc-200"
                    >
                      <td className="py-2 px-3 font-mono">{p.tx_ref || p.id}</td>
                      <td className="py-2 px-3">{p.user_email}</td>
                      <td className="py-2 px-3 font-semibold">{p.plan}</td>
                      <td className="py-2 px-3 font-bold">
                        {formatMoney(p.amount, p.currency)}
                      </td>
                      <td className="py-2 px-3">{p.payment_method}</td>
                      <td className="py-2 px-3">
                        <span className="px-2 py-0.5 rounded-full bg-purple-500/15 text-purple-400 font-bold">
                          {p.status}
                        </span>
                      </td>
                      <td className="py-2 px-3 text-zinc-400">
                        {p.date ? new Date(p.date).toLocaleString() : ''}
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </div>
        </div>
      )}

      {/* TAB 8: PROMOTIONS & COUPONS */}
      {activeTab === 'promotions' && (
        <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
          <form
            onSubmit={handleCreatePromotion}
            className="p-6 rounded-2xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 space-y-3"
          >
            <h3 className="text-base font-bold text-zinc-900 dark:text-white">
              Create Promotion / Coupon Code
            </h3>
            <div className="grid grid-cols-2 gap-3">
              <input
                type="text"
                required
                placeholder="Code (e.g. KAMPALA20)"
                value={promoForm.code}
                onChange={(e) => setPromoForm({ ...promoForm, code: e.target.value.toUpperCase() })}
                className="px-3 py-2 rounded-xl bg-zinc-100 dark:bg-surface-800 text-xs text-zinc-900 dark:text-white"
              />
              <input
                type="text"
                required
                placeholder="Campaign Name"
                value={promoForm.name}
                onChange={(e) => setPromoForm({ ...promoForm, name: e.target.value })}
                className="px-3 py-2 rounded-xl bg-zinc-100 dark:bg-surface-800 text-xs text-zinc-900 dark:text-white"
              />
            </div>
            <div className="grid grid-cols-2 gap-3">
              <select
                value={promoForm.discount_type}
                onChange={(e) => setPromoForm({ ...promoForm, discount_type: e.target.value })}
                className="px-3 py-2 rounded-xl bg-zinc-100 dark:bg-surface-800 text-xs text-zinc-900 dark:text-white"
              >
                <option value="percentage">Percentage Discount (%)</option>
                <option value="fixed_amount">Fixed Amount Discount</option>
                <option value="free_trial">Free Trial Days</option>
              </select>
              <input
                type="number"
                required
                placeholder="Discount Value (e.g. 20)"
                value={promoForm.discount_value}
                onChange={(e) => setPromoForm({ ...promoForm, discount_value: e.target.value })}
                className="px-3 py-2 rounded-xl bg-zinc-100 dark:bg-surface-800 text-xs text-zinc-900 dark:text-white"
              />
            </div>
            <button
              type="submit"
              className="px-4 py-2 rounded-xl bg-purple-600 text-white text-xs font-bold"
            >
              Save Promotion Code
            </button>
          </form>

          <div className="p-6 rounded-2xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 space-y-2">
            <h3 className="text-base font-bold text-zinc-900 dark:text-white mb-2">
              Configured Promotional Codes ({promotions.length})
            </h3>
            {promotions.map((pr) => (
              <div
                key={pr.id}
                className="flex items-center justify-between p-3 rounded-xl bg-zinc-50 dark:bg-surface-800 text-xs"
              >
                <div>
                  <div className="font-bold text-zinc-900 dark:text-white">
                    {pr.code} — {pr.name}
                  </div>
                  <div className="text-zinc-400">
                    {pr.discount_type}: {pr.discount_value} • Redeemed: {pr.current_redemptions}
                  </div>
                </div>
                <span
                  className={`px-2 py-0.5 rounded-full font-bold ${
                    pr.is_active
                      ? 'bg-emerald-500/15 text-emerald-400'
                      : 'bg-zinc-500/15 text-zinc-400'
                  }`}
                >
                  {pr.is_active ? 'ACTIVE' : 'INACTIVE'}
                </span>
              </div>
            ))}
          </div>
        </div>
      )}

      {/* TAB 9: DEVICES & OFFLINE DOWNLOADS */}
      {activeTab === 'devices' && (
        <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
          <div className="p-6 rounded-2xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800">
            <h3 className="text-base font-bold text-zinc-900 dark:text-white mb-3">
              Registered Subscriber Devices ({devicesDownloads.devices.length})
            </h3>
            <div className="space-y-2">
              {devicesDownloads.devices.map((d) => (
                <div
                  key={d.id}
                  className="flex items-center justify-between p-3 rounded-xl bg-zinc-50 dark:bg-surface-800 text-xs"
                >
                  <div>
                    <div className="font-bold text-zinc-900 dark:text-white">
                      {d.device_name} ({d.platform})
                    </div>
                    <div className="text-zinc-400">
                      {d.user_email} • IP: {d.last_ip || 'N/A'}
                    </div>
                  </div>
                  <span className="text-emerald-400 font-bold">{d.device_type}</span>
                </div>
              ))}
            </div>
          </div>

          <div className="p-6 rounded-2xl bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800">
            <h3 className="text-base font-bold text-zinc-900 dark:text-white mb-3">
              Active Offline Download Licenses ({devicesDownloads.downloads.length})
            </h3>
            <div className="space-y-2">
              {devicesDownloads.downloads.map((dl) => (
                <div
                  key={dl.id}
                  className="flex items-center justify-between p-3 rounded-xl bg-zinc-50 dark:bg-surface-800 text-xs"
                >
                  <div>
                    <div className="font-bold text-zinc-900 dark:text-white">
                      {dl.content_type} #{dl.content_id} • {dl.quality} ({dl.size_mb} MB)
                    </div>
                    <div className="text-zinc-400">{dl.user_email}</div>
                  </div>
                  <span className="text-purple-400 font-bold uppercase">{dl.status}</span>
                </div>
              ))}
            </div>
          </div>
        </div>
      )}
    </div>
  )
}
