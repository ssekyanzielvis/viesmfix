import React, { useState } from 'react'
import { useNavigate, Link } from 'react-router-dom'
import { api } from '@/lib/api'
import { 
  UserPlus, 
  ArrowLeft, 
  Shield, 
  ShieldCheck, 
  ShieldAlert, 
  Crown, 
  Check, 
  Loader2, 
  Sparkles, 
  Lock, 
  Eye, 
  EyeOff, 
  Copy, 
  CheckCheck, 
  Globe, 
  CreditCard, 
  AlertCircle, 
  Tv, 
  Film, 
  MessageCircle, 
  DollarSign, 
  Headphones, 
  KeyRound,
  FileText,
  UserCheck,
  Upload,
  Image as ImageIcon,
  Camera,
  RefreshCw,
  Palette,
  Trash2
} from 'lucide-react'

export interface RoleDetail {
  role: string
  name: string
  badge: string
  tier: string
  badgeColor: string
  description: string
  permissions: string[]
  accessiblePages: string[]
  restrictedPages: string[]
}

const ROLES_INFO: Record<string, RoleDetail> = {
  super_admin: {
    role: 'super_admin',
    name: 'Super Admin',
    badge: 'SUPER ADMIN',
    tier: 'Tier 1 — Root Infrastructure Authority',
    badgeColor: 'bg-purple-100 text-purple-700 dark:bg-purple-900/40 dark:text-purple-300 border-purple-300 dark:border-purple-800',
    description: 'Complete unconstrained root authority over all platform infrastructure, roles, database, financial auditing, and security protocols.',
    permissions: [
      'Unrestricted Root Access',
      'Manage & Provision System Roles',
      'Deploy Feature Flags & Settings',
      'Manage User Accounts & Bans',
      'Publish & Curate Content Catalog',
      'Inspect Financials & Payouts',
      'Issue Emergency Broadcast Notifications',
      'Permanently Delete Users'
    ],
    accessiblePages: ['All CMS Pages', 'Admin Control Center', 'Database & Feature Flags', 'Reports & Analytics', 'Users & Roles'],
    restrictedPages: []
  },
  admin: {
    role: 'admin',
    name: 'General Admin',
    badge: 'ADMIN',
    tier: 'Tier 2 — Enterprise Operations Director',
    badgeColor: 'bg-blue-100 text-blue-700 dark:bg-blue-900/40 dark:text-blue-300 border-blue-300 dark:border-blue-800',
    description: 'High-level operational leadership across catalog publishing, subscriber user base, live sports programming, and system announcements.',
    permissions: [
      'Catalog & Content Operations',
      'Subscriber Account Lifecycle',
      'Broadcast Push & Notifications',
      'Category & Tag Hierarchy',
      'Sports CMS Schedule Control',
      'Support Ticket Escalations',
      'Audit Trail Inspection'
    ],
    accessiblePages: ['Dashboard', 'Content & Catalog', 'Categories', 'Live', 'Sports CMS', 'Users', 'Notifications', 'Reports', 'Support Tickets'],
    restrictedPages: ['Admin Control Center System Flags', 'Permanently Delete Super Admins']
  },
  content_admin: {
    role: 'content_admin',
    name: 'Content Admin',
    badge: 'CONTENT ADMIN',
    tier: 'Tier 3 — Studio & Catalog Curator',
    badgeColor: 'bg-emerald-100 text-emerald-700 dark:bg-emerald-900/40 dark:text-emerald-300 border-emerald-300 dark:border-emerald-800',
    description: 'Curates and ingests movies, TV series, media stream transcoders, live channel feeds, sports broadcasts, and AI Movie DNA metadata.',
    permissions: [
      'Ingest & Transcode Video Masters',
      'Manage Movie & Series Metadata',
      'TMDB Catalog Sync & Proxy',
      'AI Movie DNA Analysis',
      'Curate Genre & Category Billboards',
      'Live Channel Schedule Control'
    ],
    accessiblePages: ['Content & Catalog', 'Add Content', 'Movies', 'Live', 'Categories', 'Sports CMS', 'Movie DNA'],
    restrictedPages: ['Admin Control Center', 'Payment Transactions', 'User Account Deletion']
  },
  finance_admin: {
    role: 'finance_admin',
    name: 'Finance Admin',
    badge: 'FINANCE',
    tier: 'Tier 3 — Monetization & Revenue Auditor',
    badgeColor: 'bg-amber-100 text-amber-700 dark:bg-amber-900/40 dark:text-amber-300 border-amber-300 dark:border-amber-800',
    description: 'Oversees mobile money payments (MTN MoMo, Airtel Money), subscription tiers, TVOD/PPV purchases, and coupon management.',
    permissions: [
      'Audit Payment Transactions',
      'Configure Subscription Pricing & Tiers',
      'Issue & Monitor Promo Coupons',
      'Export Revenue & Churn Analytics',
      'Inspect Billing Telemetry'
    ],
    accessiblePages: ['Dashboard (Financials)', 'Reports & Analytics', 'Subscription Tiers', 'Payment Logs'],
    restrictedPages: ['Catalog Transcoding', 'User Role Elevation', 'Community Comments']
  },
  moderator: {
    role: 'moderator',
    name: 'Moderator',
    badge: 'MODERATOR',
    tier: 'Tier 3 — Community Trust & Safety',
    badgeColor: 'bg-orange-100 text-orange-700 dark:bg-orange-900/40 dark:text-orange-300 border-orange-300 dark:border-orange-800',
    description: 'Enforces community standards, monitors user discussions, reviews flagged comments & ratings, and suspends abusive accounts.',
    permissions: [
      'Approve & Redact Comments',
      'Review & Moderate Film Ratings',
      'Suspend & Ban Toxic Accounts',
      'View User Activity Timeline',
      'AI Toxicity Content Scanning'
    ],
    accessiblePages: ['Comments Moderation', 'Ratings & Reviews', 'Users Directory (Moderation view)'],
    restrictedPages: ['Admin Control Center', 'Financial Payouts', 'Catalog Uploads']
  },
  support_agent: {
    role: 'support_agent',
    name: 'Support Agent',
    badge: 'SUPPORT',
    tier: 'Tier 3 — Customer Success & Resolution',
    badgeColor: 'bg-cyan-100 text-cyan-700 dark:bg-cyan-900/40 dark:text-cyan-300 border-cyan-300 dark:border-cyan-800',
    description: 'Assists subscribers with playback, account access, subscription validation, ticket resolution, and temporary credential dispatches.',
    permissions: [
      'Resolve Inbound Support Tickets',
      'Inspect Subscriber Profile Dossier',
      'Generate Secure Password Resets',
      'Verify Active Subscriptions',
      'Submit Diagnostic Playback Reports'
    ],
    accessiblePages: ['Support Tickets', 'Users Directory (Dossier view)'],
    restrictedPages: ['Admin Control Center', 'Catalog Publishing', 'Financial Setting Modifiers']
  },
  vip_user: {
    role: 'vip_user',
    name: 'VIP Premium Subscriber',
    badge: 'VIP',
    tier: 'Tier 4 — Premium Consumer Tier',
    badgeColor: 'bg-yellow-100 text-yellow-700 dark:bg-yellow-900/40 dark:text-yellow-300 border-yellow-300 dark:border-yellow-800',
    description: 'Distinguished customer account with 4K Ultra HD adaptive playback, ad-free streaming, offline downloads, and priority customer care.',
    permissions: [
      'Stream 4K Ultra HD & Dolby 5.1',
      'Unlimited Offline Movie Downloads',
      'Ad-Free Live & VOD Playback',
      'Priority Queue for Support Tickets',
      'Post Reviews & Create Watchlists'
    ],
    accessiblePages: ['Consumer Streaming App (Mobile & Web)', 'VIP Live Channels', '4K Downloads'],
    restrictedPages: ['Admin CMS Management']
  },
  user: {
    role: 'user',
    name: 'User (Standard Subscriber)',
    badge: 'USER',
    tier: 'Tier 4 — Standard Consumer Tier',
    badgeColor: 'bg-zinc-100 text-zinc-700 dark:bg-zinc-800 dark:text-zinc-300 border-zinc-300 dark:border-zinc-700',
    description: 'Standard registered platform subscriber with ad-supported access, standard streaming, personal watchlists, and community participation.',
    permissions: [
      'Adaptive SD/HD Streaming',
      'Save Movies to Personal Watchlist',
      'Post Comments on Titles',
      'Submit Star Ratings & Feedback',
      'Browse Public VOD Catalog'
    ],
    accessiblePages: ['Consumer Streaming App (Mobile & Web)'],
    restrictedPages: ['Admin CMS Management']
  }
}

const COMMON_COUNTRIES = [
  'Uganda', 'Kenya', 'Tanzania', 'Rwanda', 'Nigeria', 'South Africa', 'United Kingdom', 'United States', 'Canada'
]

export const PRESET_AVATARS = [
  { id: 'dicebear_1', label: 'Adventurer', url: 'https://api.dicebear.com/7.x/adventurer/svg?seed=Felix' },
  { id: 'dicebear_2', label: 'Bot 4K', url: 'https://api.dicebear.com/7.x/bottts/svg?seed=ViesmBot' },
  { id: 'dicebear_3', label: 'Cinema Pro', url: 'https://api.dicebear.com/7.x/micah/svg?seed=Director' },
  { id: 'dicebear_4', label: 'Movie Star', url: 'https://api.dicebear.com/7.x/lorelei/svg?seed=Champion' },
  { id: 'dicebear_5', label: 'Fanatic', url: 'https://api.dicebear.com/7.x/thumbs/svg?seed=ViesmFan' },
  { id: 'photo_1', label: 'Uganda Creator', url: 'https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=150' },
  { id: 'photo_2', label: 'Film Producer', url: 'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=150' },
  { id: 'photo_3', label: 'VIP Streamer', url: 'https://images.unsplash.com/photo-1500648767791-00dcc994a43e?w=150' },
]

export default function CreateUser() {
  const navigate = useNavigate()

  // Form State
  const [formData, setFormData] = useState({
    username: 'ABDULSALAM',
    email: 'abdulsalamssekyanzi@gmail.com',
    password: 'TempPassword2026!',
    role: 'user',
    plan: 'Free',
    country: 'Uganda',
    phone: '+256 700 000000',
    status: 'active',
    bio: ''
  })

  // Profile Image State
  const [avatarMode, setAvatarMode] = useState<'upload' | 'preset' | 'url'>('upload')
  const [customAvatarUrl, setCustomAvatarUrl] = useState('')
  const [selectedAvatarUrl, setSelectedAvatarUrl] = useState('')
  const [avatarFilePreview, setAvatarFilePreview] = useState<string | null>(null)
  const [uploadingAvatar, setUploadingAvatar] = useState(false)
  const [avatarSeed, setAvatarSeed] = useState('Felix')

  const [showPassword, setShowPassword] = useState(false)
  const [copiedPass, setCopiedPass] = useState(false)
  const [submitting, setSubmitting] = useState(false)
  const [feedback, setFeedback] = useState<{ type: 'success' | 'error'; message: string } | null>(null)

  // Current Role detail
  const currentRole = ROLES_INFO[formData.role] || ROLES_INFO.user

  // Effective avatar URL
  const computedAvatar = selectedAvatarUrl || (
    customAvatarUrl.trim() 
      ? customAvatarUrl.trim() 
      : `https://api.dicebear.com/7.x/identicon/svg?seed=${encodeURIComponent(formData.username.trim() || 'user')}`
  )

  // Handle local file upload
  const handleAvatarFileUpload = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0]
    if (!file) return

    // Show client preview immediately
    const reader = new FileReader()
    reader.onload = (ev) => {
      const dataUrl = ev.target?.result as string
      setAvatarFilePreview(dataUrl)
      setSelectedAvatarUrl(dataUrl)
    }
    reader.readAsDataURL(file)

    // Attempt backend upload to persist in /avatars directory
    setUploadingAvatar(true)
    try {
      const uploadForm = new FormData()
      uploadForm.append('file', file)
      const res = await api.post('/admin/upload-avatar', uploadForm, {
        headers: { 'Content-Type': 'multipart/form-data' }
      })
      if (res.data?.avatar_url) {
        setSelectedAvatarUrl(res.data.avatar_url)
      }
    } catch (err) {
      console.warn('Backend upload fell back to data URL', err)
    } finally {
      setUploadingAvatar(false)
    }
  }

  // Shuffle dynamic seed
  const randomizeSeed = () => {
    const newSeed = 'seed-' + Math.random().toString(36).substring(2, 8)
    setAvatarSeed(newSeed)
    const genUrl = `https://api.dicebear.com/7.x/adventurer/svg?seed=${newSeed}`
    setSelectedAvatarUrl(genUrl)
  }

  // Password Generator
  const generatePassword = () => {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789!@#$%^&*'
    let pass = 'Viesm-'
    for (let i = 0; i < 8; i++) {
      pass += chars.charAt(Math.floor(Math.random() * chars.length))
    }
    pass += '!'
    setFormData(prev => ({ ...prev, password: pass }))
  }

  const copyPassword = () => {
    navigator.clipboard.writeText(formData.password)
    setCopiedPass(true)
    setTimeout(() => setCopiedPass(false), 2000)
  }

  // Submit Handler
  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault()
    if (!formData.username.trim() || !formData.email.trim()) {
      setFeedback({ type: 'error', message: 'Username and Email Address are required fields.' })
      return
    }

    setSubmitting(true)
    setFeedback(null)

    try {
      const res = await api.post('/admin/users', {
        username: formData.username.trim(),
        email: formData.email.trim().toLowerCase(),
        password: formData.password || 'TempPassword2026!',
        role: formData.role,
        plan: formData.plan,
        status: formData.status,
        country: formData.country,
        phone: formData.phone,
        bio: formData.bio,
        avatar_url: computedAvatar
      })

      if (res.data?.success || res.data?.user) {
        setFeedback({
          type: 'success',
          message: `User "${formData.username}" provisioned successfully with role "${currentRole.name}" and profile image in auth.users and profiles database!`
        })
        setTimeout(() => {
          navigate('/users')
        }, 1800)
      } else {
        throw new Error(res.data?.detail || 'Failed to create user.')
      }
    } catch (err: any) {
      const errorMsg = err?.response?.data?.detail || err?.response?.data?.error || err?.message || 'Failed to register account.'
      setFeedback({ type: 'error', message: String(errorMsg) })
    } finally {
      setSubmitting(false)
    }
  }

  return (
    <div className="space-y-6 max-w-7xl mx-auto pb-16 animate-fade-in">
      {/* Top Breadcrumb & Return Action */}
      <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-4 border-b border-zinc-200 dark:border-zinc-800 pb-4">
        <div className="flex items-center gap-3">
          <button
            type="button"
            onClick={() => navigate('/users')}
            className="p-2 rounded-xl border border-zinc-200 dark:border-zinc-800 bg-white dark:bg-zinc-900 text-zinc-600 dark:text-zinc-400 hover:text-zinc-900 dark:hover:text-white hover:bg-zinc-100 dark:hover:bg-zinc-800 transition-colors shadow-sm"
            title="Return to Users Directory"
          >
            <ArrowLeft size={16} />
          </button>
          <div>
            <div className="flex items-center gap-2 text-xs text-zinc-500 dark:text-zinc-400 mb-0.5">
              <Link to="/users" className="hover:underline">User Management</Link>
              <span>/</span>
              <span className="text-zinc-800 dark:text-zinc-200 font-medium">Provisioning</span>
            </div>
            <h1 className="text-xl sm:text-2xl font-bold tracking-tight text-zinc-950 dark:text-white flex items-center gap-2.5">
              <div className="w-8 h-8 rounded-xl bg-zinc-900 text-white dark:bg-white dark:text-zinc-950 flex items-center justify-center font-bold shadow-sm">
                <UserPlus size={16} />
              </div>
              <span>Create New User / Administrator</span>
            </h1>
          </div>
        </div>

        {/* Database Status Chip */}
        <div className="flex items-center gap-2 px-3 py-1.5 rounded-full bg-emerald-50 dark:bg-emerald-950/40 border border-emerald-200 dark:border-emerald-800/60 text-emerald-700 dark:text-emerald-300 text-xs font-semibold">
          <span className="w-2 h-2 rounded-full bg-emerald-500 animate-pulse" />
          <span>Database Synchronized: auth.users + profiles</span>
        </div>
      </div>

      {/* Feedback Banner */}
      {feedback && (
        <div
          className={`p-4 rounded-2xl flex items-center gap-3 text-sm font-semibold transition-all shadow-sm ${
            feedback.type === 'success'
              ? 'bg-emerald-50 text-emerald-900 border border-emerald-200 dark:bg-emerald-950/40 dark:text-emerald-200 dark:border-emerald-800'
              : 'bg-red-50 text-red-900 border border-red-200 dark:bg-red-950/40 dark:text-red-200 dark:border-red-800'
          }`}
        >
          {feedback.type === 'success' ? (
            <Check className="shrink-0 text-emerald-600 dark:text-emerald-400" size={18} />
          ) : (
            <AlertCircle className="shrink-0 text-red-600 dark:text-red-400" size={18} />
          )}
          <span>{feedback.message}</span>
        </div>
      )}

      {/* Main Form Grid */}
      <div className="grid grid-cols-1 lg:grid-cols-12 gap-6">
        {/* Left Form Column (7 Cols) */}
        <form onSubmit={handleSubmit} className="lg:col-span-7 space-y-5">
          {/* Section 1: Credentials & Identity */}
          <div className="bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800 rounded-2xl p-5 sm:p-6 shadow-sm space-y-4">
            <div className="flex items-center gap-2 border-b border-zinc-100 dark:border-zinc-800/80 pb-3">
              <KeyRound size={16} className="text-zinc-600 dark:text-zinc-400" />
              <h2 className="text-sm font-bold text-zinc-950 dark:text-white uppercase tracking-wider">
                1. Identity & System Credentials
              </h2>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
              <div className="space-y-1.5">
                <label className="text-xs font-bold text-zinc-800 dark:text-zinc-200 flex items-center justify-between">
                  <span>Username *</span>
                  <span className="text-[11px] text-zinc-400 font-normal">Alphanumeric ID</span>
                </label>
                <input
                  type="text"
                  required
                  placeholder="e.g. ABDULSALAM"
                  value={formData.username}
                  onChange={e => setFormData({ ...formData, username: e.target.value })}
                  className="w-full px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white placeholder:text-zinc-400 text-sm font-medium outline-none focus:ring-2 focus:ring-zinc-900 dark:focus:ring-white transition-all"
                />
              </div>

              <div className="space-y-1.5">
                <label className="text-xs font-bold text-zinc-800 dark:text-zinc-200 flex items-center justify-between">
                  <span>Email Address *</span>
                  <span className="text-[11px] text-zinc-400 font-normal">Primary Auth</span>
                </label>
                <input
                  type="email"
                  required
                  placeholder="abdulsalamssekyanzi@gmail.com"
                  value={formData.email}
                  onChange={e => setFormData({ ...formData, email: e.target.value })}
                  className="w-full px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white placeholder:text-zinc-400 text-sm font-medium outline-none focus:ring-2 focus:ring-zinc-900 dark:focus:ring-white transition-all"
                />
              </div>
            </div>

            {/* Password Field with Generator & Toggle */}
            <div className="grid grid-cols-1 sm:grid-cols-2 gap-4 pt-1">
              <div className="space-y-1.5">
                <div className="flex items-center justify-between">
                  <label className="text-xs font-bold text-zinc-800 dark:text-zinc-200">Initial Password *</label>
                  <button
                    type="button"
                    onClick={generatePassword}
                    className="text-[11px] font-semibold text-blue-600 dark:text-blue-400 hover:underline flex items-center gap-1"
                  >
                    <Sparkles size={11} />
                    <span>Generate Strong</span>
                  </button>
                </div>
                <div className="relative">
                  <input
                    type={showPassword ? 'text' : 'password'}
                    required
                    value={formData.password}
                    onChange={e => setFormData({ ...formData, password: e.target.value })}
                    className="w-full pl-3.5 pr-16 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white text-sm font-mono outline-none focus:ring-2 focus:ring-zinc-900 dark:focus:ring-white transition-all"
                  />
                  <div className="absolute right-2 top-1/2 -translate-y-1/2 flex items-center gap-1 text-zinc-400">
                    <button
                      type="button"
                      onClick={() => setShowPassword(!showPassword)}
                      className="p-1 hover:text-zinc-700 dark:hover:text-zinc-200 transition-colors"
                      title={showPassword ? 'Hide password' : 'Show password'}
                    >
                      {showPassword ? <EyeOff size={14} /> : <Eye size={14} />}
                    </button>
                    <button
                      type="button"
                      onClick={copyPassword}
                      className="p-1 hover:text-zinc-700 dark:hover:text-zinc-200 transition-colors"
                      title="Copy to clipboard"
                    >
                      {copiedPass ? <CheckCheck size={14} className="text-emerald-500" /> : <Copy size={14} />}
                    </button>
                  </div>
                </div>
              </div>

              <div className="space-y-1.5">
                <label className="text-xs font-bold text-zinc-800 dark:text-zinc-200">Contact Phone Number</label>
                <input
                  type="text"
                  placeholder="+256 700 000000"
                  value={formData.phone}
                  onChange={e => setFormData({ ...formData, phone: e.target.value })}
                  className="w-full px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white text-sm font-medium outline-none focus:ring-2 focus:ring-zinc-900 dark:focus:ring-white transition-all"
                />
              </div>
            </div>
          </div>

          {/* Section 2: Profile Picture & Avatar Studio */}
          <div className="bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800 rounded-2xl p-5 sm:p-6 shadow-sm space-y-4">
            <div className="flex items-center justify-between border-b border-zinc-100 dark:border-zinc-800/80 pb-3">
              <div className="flex items-center gap-2">
                <Camera size={16} className="text-zinc-600 dark:text-zinc-400" />
                <h2 className="text-sm font-bold text-zinc-950 dark:text-white uppercase tracking-wider">
                  2. User Profile Image & Avatar
                </h2>
              </div>
              <span className="text-[11px] text-zinc-500 font-medium">JPG, PNG, WebP or SVG</span>
            </div>

            {/* Mode Selector Tabs */}
            <div className="flex rounded-xl bg-zinc-100 dark:bg-zinc-800 p-1 gap-1 text-xs font-semibold">
              <button
                type="button"
                onClick={() => setAvatarMode('upload')}
                className={`flex-1 py-1.5 px-3 rounded-lg flex items-center justify-center gap-1.5 transition-all ${
                  avatarMode === 'upload'
                    ? 'bg-white dark:bg-zinc-900 text-zinc-900 dark:text-white shadow-xs font-bold'
                    : 'text-zinc-600 dark:text-zinc-400 hover:text-zinc-900 dark:hover:text-white'
                }`}
              >
                <Upload size={13} />
                <span>Upload File</span>
              </button>
              <button
                type="button"
                onClick={() => setAvatarMode('preset')}
                className={`flex-1 py-1.5 px-3 rounded-lg flex items-center justify-center gap-1.5 transition-all ${
                  avatarMode === 'preset'
                    ? 'bg-white dark:bg-zinc-900 text-zinc-900 dark:text-white shadow-xs font-bold'
                    : 'text-zinc-600 dark:text-zinc-400 hover:text-zinc-900 dark:hover:text-white'
                }`}
              >
                <Palette size={13} />
                <span>Preset Avatars</span>
              </button>
              <button
                type="button"
                onClick={() => setAvatarMode('url')}
                className={`flex-1 py-1.5 px-3 rounded-lg flex items-center justify-center gap-1.5 transition-all ${
                  avatarMode === 'url'
                    ? 'bg-white dark:bg-zinc-900 text-zinc-900 dark:text-white shadow-xs font-bold'
                    : 'text-zinc-600 dark:text-zinc-400 hover:text-zinc-900 dark:hover:text-white'
                }`}
              >
                <ImageIcon size={13} />
                <span>Custom URL</span>
              </button>
            </div>

            {/* Mode 1: Upload File */}
            {avatarMode === 'upload' && (
              <div className="space-y-3">
                <div className="flex items-center gap-4">
                  <div className="relative group shrink-0">
                    <img
                      src={computedAvatar}
                      alt="Avatar Preview"
                      className="w-16 h-16 rounded-2xl object-cover bg-zinc-100 dark:bg-zinc-800 border-2 border-zinc-200 dark:border-zinc-700 shadow-sm"
                    />
                    {uploadingAvatar && (
                      <div className="absolute inset-0 bg-black/60 rounded-2xl flex items-center justify-center text-white">
                        <Loader2 size={18} className="animate-spin" />
                      </div>
                    )}
                  </div>

                  <div className="flex-1 space-y-1">
                    <label className="block text-xs font-bold text-zinc-800 dark:text-zinc-200">
                      Upload Profile Photo
                    </label>
                    <p className="text-[11px] text-zinc-500 dark:text-zinc-400">
                      Select photo from your system. Saved automatically to platform media storage.
                    </p>
                    <input
                      type="file"
                      accept="image/png, image/jpeg, image/webp, image/gif, image/svg+xml"
                      onChange={handleAvatarFileUpload}
                      className="block w-full text-xs text-zinc-500 file:mr-3 file:py-1.5 file:px-3 file:rounded-xl file:border-0 file:text-xs file:font-bold file:bg-zinc-900 file:text-white hover:file:bg-black dark:file:bg-white dark:file:text-zinc-950 cursor-pointer pt-1"
                    />
                  </div>
                </div>
              </div>
            )}

            {/* Mode 2: Presets & Generator */}
            {avatarMode === 'preset' && (
              <div className="space-y-3">
                <div className="flex items-center justify-between">
                  <label className="text-xs font-bold text-zinc-800 dark:text-zinc-200">
                    Select a Stylized Character / Avatar Preset
                  </label>
                  <button
                    type="button"
                    onClick={randomizeSeed}
                    className="text-[11px] font-semibold text-blue-600 dark:text-blue-400 hover:underline flex items-center gap-1"
                  >
                    <RefreshCw size={11} />
                    <span>Shuffle Generator Seed</span>
                  </button>
                </div>

                <div className="grid grid-cols-4 sm:grid-cols-8 gap-2">
                  {PRESET_AVATARS.map(preset => {
                    const isSelected = selectedAvatarUrl === preset.url
                    return (
                      <button
                        key={preset.id}
                        type="button"
                        onClick={() => {
                          setSelectedAvatarUrl(preset.url)
                          setCustomAvatarUrl('')
                        }}
                        className={`group relative p-1 rounded-xl border transition-all flex flex-col items-center gap-1 ${
                          isSelected
                            ? 'border-blue-600 dark:border-blue-400 bg-blue-50/50 dark:bg-blue-950/30 ring-2 ring-blue-500/20'
                            : 'border-zinc-200 dark:border-zinc-800 hover:border-zinc-300 dark:hover:border-zinc-700 bg-zinc-50/50 dark:bg-zinc-950/50'
                        }`}
                      >
                        <img
                          src={preset.url}
                          alt={preset.label}
                          className="w-10 h-10 rounded-lg object-cover"
                        />
                        <span className="text-[9px] font-medium text-zinc-600 dark:text-zinc-400 truncate w-full text-center">
                          {preset.label}
                        </span>
                        {isSelected && (
                          <div className="absolute -top-1 -right-1 w-4 h-4 rounded-full bg-blue-600 text-white flex items-center justify-center">
                            <Check size={9} strokeWidth={3} />
                          </div>
                        )}
                      </button>
                    )
                  })}
                </div>
              </div>
            )}

            {/* Mode 3: Custom URL */}
            {avatarMode === 'url' && (
              <div className="space-y-2">
                <label className="text-xs font-bold text-zinc-800 dark:text-zinc-200">
                  Direct Avatar Image URL
                </label>
                <div className="flex gap-2">
                  <input
                    type="url"
                    placeholder="https://images.unsplash.com/... or https://cdn.example.com/avatar.jpg"
                    value={customAvatarUrl}
                    onChange={e => {
                      setCustomAvatarUrl(e.target.value)
                      setSelectedAvatarUrl('')
                    }}
                    className="flex-1 px-3.5 py-2 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white text-xs outline-none focus:ring-2 focus:ring-zinc-900 dark:focus:ring-white transition-all"
                  />
                  {customAvatarUrl && (
                    <button
                      type="button"
                      onClick={() => setCustomAvatarUrl('')}
                      className="px-3 py-2 rounded-xl border border-zinc-200 dark:border-zinc-800 hover:bg-zinc-100 text-zinc-500 text-xs font-semibold"
                    >
                      Clear
                    </button>
                  )}
                </div>
              </div>
            )}

            {/* Current Active Avatar Summary Bar */}
            <div className="flex items-center justify-between p-2.5 rounded-xl bg-zinc-50/80 dark:bg-zinc-950/60 border border-zinc-200/60 dark:border-zinc-800/60 text-xs">
              <div className="flex items-center gap-2">
                <img src={computedAvatar} alt="Active" className="w-6 h-6 rounded-full object-cover" />
                <span className="text-zinc-500 text-[11px] truncate max-w-[280px]">
                  {selectedAvatarUrl ? 'Custom Image Selected' : customAvatarUrl ? 'Image URL Specified' : 'Identicon System Avatar'}
                </span>
              </div>
              <button
                type="button"
                onClick={() => {
                  setSelectedAvatarUrl('')
                  setCustomAvatarUrl('')
                  setAvatarFilePreview(null)
                }}
                className="text-[11px] text-zinc-500 hover:text-red-500 font-semibold"
              >
                Reset Default
              </button>
            </div>
          </div>

          {/* Section 3: Role Selection & Authority Tier */}
          <div className="bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800 rounded-2xl p-5 sm:p-6 shadow-sm space-y-4">
            <div className="flex items-center gap-2 border-b border-zinc-100 dark:border-zinc-800/80 pb-3">
              <Shield size={16} className="text-zinc-600 dark:text-zinc-400" />
              <h2 className="text-sm font-bold text-zinc-950 dark:text-white uppercase tracking-wider">
                3. System Role & Security Level
              </h2>
            </div>

            <div className="space-y-2">
              <label className="text-xs font-bold text-zinc-800 dark:text-zinc-200">
                System Role (Assigned System Authority)
              </label>
              <select
                value={formData.role}
                onChange={e => setFormData({ ...formData, role: e.target.value })}
                className="w-full px-3.5 py-3 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-950 dark:text-white font-bold text-sm outline-none focus:ring-2 focus:ring-zinc-900 dark:focus:ring-white transition-all cursor-pointer shadow-sm"
              >
                <option value="user">User (Standard Subscriber)</option>
                <option value="vip_user">VIP Premium Subscriber</option>
                <option value="support_agent">Support Agent</option>
                <option value="moderator">Moderator</option>
                <option value="content_admin">Content Admin</option>
                <option value="finance_admin">Finance Admin</option>
                <option value="admin">General Admin</option>
                <option value="super_admin">Super Admin</option>
              </select>
            </div>

            {/* Role Quick Indicator Banner */}
            <div className="p-3.5 rounded-xl bg-zinc-50 dark:bg-zinc-950/60 border border-zinc-200 dark:border-zinc-800/80 flex items-start gap-3">
              <span className={`px-2.5 py-1 rounded-md text-xs font-extrabold uppercase tracking-wide border shrink-0 ${currentRole.badgeColor}`}>
                {currentRole.badge}
              </span>
              <div className="space-y-1 min-w-0">
                <p className="text-xs font-semibold text-zinc-900 dark:text-zinc-100">{currentRole.tier}</p>
                <p className="text-xs text-zinc-500 dark:text-zinc-400 leading-relaxed">{currentRole.description}</p>
              </div>
            </div>
          </div>

          {/* Section 3: Subscription Tier, Territory & Acc          {/* Section 4: Subscription Tier & Regional Territory */}
          <div className="bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800 rounded-2xl p-5 sm:p-6 shadow-sm space-y-4">
            <div className="flex items-center gap-2 border-b border-zinc-100 dark:border-zinc-800/80 pb-3">
              <Globe size={16} className="text-zinc-600 dark:text-zinc-400" />
              <h2 className="text-sm font-bold text-zinc-950 dark:text-white uppercase tracking-wider">
                4. Subscription Tier & Regional Territory
              </h2>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
              <div className="space-y-1.5">
                <label className="text-xs font-bold text-zinc-800 dark:text-zinc-200">Subscription Tier</label>
                <select
                  value={formData.plan}
                  onChange={e => setFormData({ ...formData, plan: e.target.value })}
                  className="w-full px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white text-sm font-semibold outline-none focus:ring-2 focus:ring-zinc-900 dark:focus:ring-white transition-all cursor-pointer"
                >
                  <option value="Free">Free (Standard)</option>
                  <option value="VIP Monthly">VIP Monthly (UGX 20,000 / $5.50)</option>
                  <option value="VIP Annual">VIP Annual (UGX 180,000 / $48.00)</option>
                  <option value="Enterprise Studio">Enterprise Studio Pass</option>
                </select>
              </div>

              <div className="space-y-1.5">
                <label className="text-xs font-bold text-zinc-800 dark:text-zinc-200">Account Access Status</label>
                <select
                  value={formData.status}
                  onChange={e => setFormData({ ...formData, status: e.target.value })}
                  className="w-full px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white text-sm font-semibold outline-none focus:ring-2 focus:ring-zinc-900 dark:focus:ring-white transition-all cursor-pointer"
                >
                  <option value="active">Active (Full Access)</option>
                  <option value="suspended">Suspended (Temporary Hold)</option>
                  <option value="banned">Banned (Blocked from Login)</option>
                </select>
              </div>
            </div>

            {/* Country / Territory */}
            <div className="space-y-2 pt-1">
              <label className="text-xs font-bold text-zinc-800 dark:text-zinc-200">Country / Territory</label>
              <input
                type="text"
                placeholder="Uganda"
                value={formData.country}
                onChange={e => setFormData({ ...formData, country: e.target.value })}
                className="w-full px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white text-sm font-medium outline-none focus:ring-2 focus:ring-zinc-900 dark:focus:ring-white transition-all"
              />
              <div className="flex flex-wrap gap-1.5 pt-1">
                {COMMON_COUNTRIES.map(c => (
                  <button
                    key={c}
                    type="button"
                    onClick={() => setFormData({ ...formData, country: c })}
                    className={`px-2.5 py-1 rounded-lg text-[11px] font-semibold border transition-all ${
                      formData.country === c
                        ? 'bg-zinc-900 text-white dark:bg-white dark:text-zinc-950 border-zinc-900 dark:border-white shadow-xs'
                        : 'bg-zinc-50 dark:bg-zinc-900 border-zinc-200 dark:border-zinc-800 text-zinc-600 dark:text-zinc-400 hover:bg-zinc-100 dark:hover:bg-zinc-800'
                    }`}
                  >
                    {c}
                  </button>
                ))}
              </div>
            </div>
          </div>

          {/* Section 5: Bio / Administrative Note */}
          <div className="bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800 rounded-2xl p-5 sm:p-6 shadow-sm space-y-3">
            <div className="flex items-center gap-2 border-b border-zinc-100 dark:border-zinc-800/80 pb-3">
              <FileText size={16} className="text-zinc-600 dark:text-zinc-400" />
              <h2 className="text-sm font-bold text-zinc-950 dark:text-white uppercase tracking-wider">
                5. Biography & Internal Administrative Note
              </h2>
            </div>

            <textarea
              rows={3}
              placeholder="e.g. Lead editor for sports catalog content and live matches broadcast monitoring..."
              value={formData.bio}
              onChange={e => setFormData({ ...formData, bio: e.target.value })}
              className="w-full px-3.5 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white placeholder:text-zinc-400 text-sm outline-none focus:ring-2 focus:ring-zinc-900 dark:focus:ring-white transition-all"
            />
          </div>

          {/* Form Actions */}
          <div className="pt-2 flex flex-col-reverse sm:flex-row items-center justify-end gap-3">
            <button
              type="button"
              onClick={() => navigate('/users')}
              className="w-full sm:w-auto px-5 py-3 rounded-xl border border-zinc-200 dark:border-zinc-800 bg-white dark:bg-zinc-900 text-zinc-700 dark:text-zinc-300 font-semibold text-sm hover:bg-zinc-100 dark:hover:bg-zinc-800 transition-colors shadow-sm"
            >
              Cancel
            </button>
            <button
              type="submit"
              disabled={submitting}
              className="w-full sm:w-auto px-7 py-3 rounded-xl bg-zinc-950 text-white hover:bg-black dark:bg-white dark:text-zinc-950 dark:hover:bg-zinc-200 font-bold text-sm flex items-center justify-center gap-2 transition-all shadow-md disabled:opacity-50"
            >
              {submitting ? (
                <>
                  <Loader2 size={16} className="animate-spin" />
                  <span>Provisioning Account...</span>
                </>
              ) : (
                <>
                  <Check size={16} />
                  <span>Create Account</span>
                </>
              )}
            </button>
          </div>
        </form>

        {/* Right Live Preview & Role Capabilities Column (5 Cols) */}
        <div className="lg:col-span-5 space-y-5">
          {/* Live User Card Preview */}
          <div className="bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800 rounded-2xl p-5 shadow-sm space-y-4">
            <div className="flex items-center justify-between border-b border-zinc-100 dark:border-zinc-800 pb-3">
              <span className="text-xs font-bold text-zinc-500 dark:text-zinc-400 uppercase tracking-wider">
                Live Dossier Preview
              </span>
              <span className="px-2 py-0.5 rounded-full text-[10px] font-bold bg-emerald-100 dark:bg-emerald-950 text-emerald-700 dark:text-emerald-300">
                PROVISION READY
              </span>
            </div>

            <div className="flex items-center gap-3.5 p-3.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800/80">
              <img
                src={computedAvatar}
                alt="Avatar"
                className="w-12 h-12 rounded-xl object-cover bg-zinc-200 dark:bg-zinc-800 border border-zinc-300 dark:border-zinc-700 shrink-0"
              />
              <div className="min-w-0 flex-1">
                <h3 className="font-bold text-sm text-zinc-950 dark:text-white truncate">
                  {formData.username || 'Username'}
                </h3>
                <p className="text-xs text-zinc-500 dark:text-zinc-400 truncate">
                  {formData.email || 'user@viesmfix.com'}
                </p>
                <div className="flex flex-wrap items-center gap-1.5 mt-1.5">
                  <span className={`px-2 py-0.5 rounded-md text-[10px] font-bold uppercase tracking-wider border ${currentRole.badgeColor}`}>
                    {currentRole.badge}
                  </span>
                  <span className="px-2 py-0.5 rounded-md text-[10px] font-semibold bg-zinc-200 dark:bg-zinc-800 text-zinc-700 dark:text-zinc-300">
                    {formData.plan}
                  </span>
                  <span className="px-2 py-0.5 rounded-md text-[10px] font-semibold bg-zinc-200 dark:bg-zinc-800 text-zinc-700 dark:text-zinc-300">
                    {formData.country}
                  </span>
                </div>
              </div>
            </div>

            <div className="space-y-2 text-xs text-zinc-600 dark:text-zinc-400">
              <div className="flex justify-between py-1 border-b border-zinc-100 dark:border-zinc-800">
                <span>Database Sync Target:</span>
                <span className="font-semibold text-zinc-800 dark:text-zinc-200">auth.users & profiles</span>
              </div>
              <div className="flex justify-between py-1 border-b border-zinc-100 dark:border-zinc-800">
                <span>Authentication Method:</span>
                <span className="font-semibold text-zinc-800 dark:text-zinc-200">Email & Encrypted Hash</span>
              </div>
              <div className="flex justify-between py-1 border-b border-zinc-100 dark:border-zinc-800">
                <span>Account Status:</span>
                <span className="capitalize font-semibold text-emerald-600 dark:text-emerald-400">{formData.status}</span>
              </div>
            </div>
          </div>

          {/* Granular Permissions & Capabilities */}
          <div className="bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800 rounded-2xl p-5 shadow-sm space-y-4">
            <div className="flex items-center gap-2 border-b border-zinc-100 dark:border-zinc-800 pb-3">
              <ShieldCheck size={16} className="text-zinc-700 dark:text-zinc-300" />
              <h3 className="text-xs font-bold text-zinc-950 dark:text-white uppercase tracking-wider">
                Granted Privileges for {currentRole.name}
              </h3>
            </div>

            <div className="space-y-2">
              {currentRole.permissions.map((perm, idx) => (
                <div key={idx} className="flex items-center gap-2 text-xs text-zinc-700 dark:text-zinc-300">
                  <div className="w-4 h-4 rounded-full bg-emerald-100 dark:bg-emerald-950/60 text-emerald-600 dark:text-emerald-400 flex items-center justify-center shrink-0">
                    <Check size={10} strokeWidth={3} />
                  </div>
                  <span>{perm}</span>
                </div>
              ))}
            </div>

            <div className="pt-3 border-t border-zinc-100 dark:border-zinc-800 space-y-2">
              <span className="text-[11px] font-bold text-zinc-500 dark:text-zinc-400 uppercase tracking-wider block">
                Accessible CMS Routes
              </span>
              <div className="flex flex-wrap gap-1.5">
                {currentRole.accessiblePages.map((page, idx) => (
                  <span
                    key={idx}
                    className="px-2 py-1 rounded-lg bg-zinc-100 dark:bg-zinc-800 text-zinc-800 dark:text-zinc-200 text-[11px] font-medium"
                  >
                    {page}
                  </span>
                ))}
              </div>
            </div>

            {currentRole.restrictedPages.length > 0 && (
              <div className="pt-2 border-t border-zinc-100 dark:border-zinc-800 space-y-2">
                <span className="text-[11px] font-bold text-red-500 uppercase tracking-wider block">
                  Restricted / Blocked Routes
                </span>
                <div className="flex flex-wrap gap-1.5">
                  {currentRole.restrictedPages.map((page, idx) => (
                    <span
                      key={idx}
                      className="px-2 py-0.5 rounded-lg bg-red-50 dark:bg-red-950/40 text-red-700 dark:text-red-300 text-[11px] font-medium border border-red-200 dark:border-red-900/50"
                    >
                      {page}
                    </span>
                  ))}
                </div>
              </div>
            )}
          </div>

          {/* Quick System Roles Reference Matrix Card */}
          <div className="bg-zinc-50 dark:bg-zinc-950/40 border border-zinc-200 dark:border-zinc-800 rounded-2xl p-5 space-y-3">
            <h4 className="text-xs font-bold text-zinc-950 dark:text-white uppercase tracking-wider flex items-center gap-1.5">
              <Crown size={14} />
              <span>Platform Role Hierarchy</span>
            </h4>
            <div className="space-y-2 text-xs">
              <div className="flex items-center justify-between p-2 rounded-lg bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800">
                <span className="font-bold text-purple-600 dark:text-purple-400">Super Admin</span>
                <span className="text-[11px] text-zinc-500">Root Infrastructure</span>
              </div>
              <div className="flex items-center justify-between p-2 rounded-lg bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800">
                <span className="font-bold text-blue-600 dark:text-blue-400">General Admin</span>
                <span className="text-[11px] text-zinc-500">Operations & Catalog</span>
              </div>
              <div className="flex items-center justify-between p-2 rounded-lg bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800">
                <span className="font-bold text-emerald-600 dark:text-emerald-400">Content Admin</span>
                <span className="text-[11px] text-zinc-500">Studio & Media</span>
              </div>
              <div className="flex items-center justify-between p-2 rounded-lg bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800">
                <span className="font-bold text-amber-600 dark:text-amber-400">Finance Admin</span>
                <span className="text-[11px] text-zinc-500">Monetization & MoMo</span>
              </div>
              <div className="flex items-center justify-between p-2 rounded-lg bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800">
                <span className="font-bold text-orange-600 dark:text-orange-400">Moderator</span>
                <span className="text-[11px] text-zinc-500">Trust & Safety</span>
              </div>
              <div className="flex items-center justify-between p-2 rounded-lg bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800">
                <span className="font-bold text-cyan-600 dark:text-cyan-400">Support Agent</span>
                <span className="text-[11px] text-zinc-500">Customer Success</span>
              </div>
              <div className="flex items-center justify-between p-2 rounded-lg bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800">
                <span className="font-bold text-yellow-600 dark:text-yellow-400">VIP Subscriber</span>
                <span className="text-[11px] text-zinc-500">4K & Ad-Free</span>
              </div>
              <div className="flex items-center justify-between p-2 rounded-lg bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800">
                <span className="font-bold text-zinc-600 dark:text-zinc-400">Standard User</span>
                <span className="text-[11px] text-zinc-500">Consumer Streaming</span>
              </div>
            </div>
          </div>
        </div>
      </div>
    </div>
  )
}
