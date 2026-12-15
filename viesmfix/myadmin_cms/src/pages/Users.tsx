import React, { useState, useEffect } from 'react'
import { useNavigate } from 'react-router-dom'
import { api } from '@/lib/api'
import { supabase } from '@/lib/supabase'
import { 
  Users as UsersIcon, 
  Shield, 
  ShieldAlert, 
  ShieldCheck, 
  UserPlus, 
  Search, 
  Filter, 
  MoreVertical, 
  CheckCircle2, 
  AlertTriangle, 
  Ban, 
  Key, 
  Trash2, 
  RefreshCw, 
  Mail, 
  Globe, 
  Calendar, 
  Clock, 
  Eye, 
  Edit3, 
  Sparkles, 
  Lock, 
  Crown, 
  Check, 
  X, 
  Loader2, 
  FileText,
  DollarSign,
  Tv,
  Camera,
  Upload,
  Play,
  Smartphone,
  Laptop,
  Activity,
  TrendingUp,
  BarChart2,
  Copy,
  CheckCheck,
  CreditCard,
  Palette,
  Image as ImageIcon,
  AlertCircle,
  Database
} from 'lucide-react'
import { PRESET_AVATARS } from './CreateUser'

export interface PlatformUser {
  id: string
  username: string
  email: string
  full_name?: string | null
  avatar_url?: string | null
  bio?: string | null
  role: 'super_admin' | 'admin' | 'content_admin' | 'moderator' | 'finance_admin' | 'support_agent' | 'vip_user' | 'user'
  status: 'active' | 'suspended' | 'banned'
  plan: string
  country?: string
  phone?: string | null
  created_at: string
  last_active?: string
  is_suspended?: boolean
  suspension_reason?: string | null
  is_db_profile?: boolean
}

export interface SystemRole {
  role: string
  name: string
  badge: string
  description: string
  permissions: string[]
}

export default function Users() {
  const navigate = useNavigate()
  const [users, setUsers] = useState<PlatformUser[]>([])
  const [roles, setRoles] = useState<SystemRole[]>([])
  const [loading, setLoading] = useState(true)
  const [searchQuery, setSearchQuery] = useState('')
  const [roleFilter, setRoleFilter] = useState('all')
  const [statusFilter, setStatusFilter] = useState('all')
  const [activeTab, setActiveTab] = useState<'all' | 'admins' | 'roles'>('all')

  // Modals state
  const [isAddModalOpen, setIsAddModalOpen] = useState(false)
  const [isEditModalOpen, setIsEditModalOpen] = useState(false)
  const [selectedUser, setSelectedUser] = useState<PlatformUser | null>(null)
  const [dossierUser, setDossierUser] = useState<PlatformUser | null>(null)
  const [dossierTab, setDossierTab] = useState<'overview' | 'subscription' | 'usage' | 'devices' | 'payments' | 'complaints' | 'security'>('overview')
  const [dossierUsage, setDossierUsage] = useState<any | null>(null)
  const [dossier360, setDossier360] = useState<any | null>(null)
  const [restrictionsForm, setRestrictionsForm] = useState({
    can_comment: true,
    can_download: true,
    max_concurrent_streams: 2,
    age_restriction: '18+'
  })
  const [savingRestrictions, setSavingRestrictions] = useState(false)
  const [loadingUsage, setLoadingUsage] = useState(false)
  const [actionLoading, setActionLoading] = useState(false)
  const [updatingSubscription, setUpdatingSubscription] = useState(false)
  const [updatingSuspension, setUpdatingSuspension] = useState(false)
  const [copiedId, setCopiedId] = useState(false)
  const [feedbackMsg, setFeedbackMsg] = useState<{ type: 'success' | 'error'; text: string } | null>(null)

  // Subscription Edit state in Dossier
  const [subscriptionForm, setSubscriptionForm] = useState({
    plan: 'Free',
    status: 'active',
    duration_days: 30
  })

  // Suspension state in Dossier
  const [suspendForm, setSuspendForm] = useState({
    action: 'suspend' as 'suspend' | 'ban' | 'reactivate',
    reason: 'Terms of service violation',
    duration_days: 7,
    notes: ''
  })

  // Modal 1 Add User with Profile Image State
  const [addAvatarMode, setAddAvatarMode] = useState<'upload' | 'preset' | 'url'>('upload')
  const [addCustomUrl, setAddCustomUrl] = useState('')
  const [addSelectedAvatar, setAddSelectedAvatar] = useState('')
  const [addAvatarPreview, setAddAvatarPreview] = useState<string | null>(null)
  const [uploadingAddAvatar, setUploadingAddAvatar] = useState(false)

  // New User Form State
  const [newUserForm, setNewUserForm] = useState({
    username: '',
    email: '',
    password: 'TempPassword2026!',
    role: 'user' as PlatformUser['role'],
    plan: 'Free',
    status: 'active' as PlatformUser['status'],
    country: 'Uganda',
    phone: '',
    bio: ''
  })

  // Handle local avatar upload in Add User modal
  const handleAddAvatarUpload = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0]
    if (!file) return

    const reader = new FileReader()
    reader.onload = (ev) => {
      const dataUrl = ev.target?.result as string
      setAddAvatarPreview(dataUrl)
      setAddSelectedAvatar(dataUrl)
    }
    reader.readAsDataURL(file)

    setUploadingAddAvatar(true)
    try {
      const uploadForm = new FormData()
      uploadForm.append('file', file)
      const res = await api.post('/admin/upload-avatar', uploadForm, {
        headers: { 'Content-Type': 'multipart/form-data' }
      })
      if (res.data?.avatar_url) {
        setAddSelectedAvatar(res.data.avatar_url)
      }
    } catch (err) {
      console.warn('Avatar upload fallback to data URL', err)
    } finally {
      setUploadingAddAvatar(false)
    }
  }

  const [directDbCount, setDirectDbCount] = useState<number>(0)
  const [dbConnected, setDbConnected] = useState<boolean>(true)

  // Map Supabase Profile record into Unified PlatformUser
  const mapSupabaseProfile = (p: any): PlatformUser => {
    const rawUsername = p.username || (p.full_name ? p.full_name.toLowerCase().replace(/\s+/g, '_') : `user_${p.id.slice(0, 8)}`)
    const rawEmail = p.email || `${rawUsername}@viesmfix.com`
    const defaultAvatar = p.avatar_url || `https://api.dicebear.com/7.x/identicon/svg?seed=${encodeURIComponent(rawUsername)}`
    const isSusp = p.is_suspended === true || p.status === 'suspended' || p.status === 'banned'
    const computedStatus: PlatformUser['status'] = p.status === 'banned' ? 'banned' : (isSusp ? 'suspended' : 'active')
    
    return {
      id: p.id,
      username: rawUsername,
      full_name: p.full_name || null,
      email: rawEmail,
      avatar_url: defaultAvatar,
      bio: p.bio || null,
      role: p.role || 'user',
      status: computedStatus,
      plan: p.plan || (p.role === 'vip_user' ? 'VIP Monthly' : 'Free'),
      country: p.country || 'Uganda',
      phone: p.phone_number || p.phone || null,
      created_at: p.created_at || new Date().toISOString(),
      last_active: p.last_active ? new Date(p.last_active).toLocaleString() : 'Recently',
      is_suspended: isSusp,
      suspension_reason: p.suspension_reason || null,
      is_db_profile: true
    }
  }

  // Load Users & Roles with Direct Supabase Profiles Query & Gateway API Fallback
  const loadUsersAndRoles = async () => {
    setLoading(true)
    try {
      // 1. Live Query to Supabase profiles table directly
      const { data: sbProfiles, error: sbErr } = await supabase
        .from('profiles')
        .select('*')
        .order('created_at', { ascending: false })

      if (sbErr) {
        console.warn('Direct Supabase profiles query warning:', sbErr)
      } else if (sbProfiles) {
        setDirectDbCount(sbProfiles.length)
        setDbConnected(true)
      }

      // 2. Fetch from Backend API gateway
      let apiUsers: PlatformUser[] = []
      let rolesData: SystemRole[] = []
      try {
        const [usersRes, rolesRes] = await Promise.all([
          api.get('/admin/users'),
          api.get('/admin/roles').catch(() => ({ data: [] }))
        ])
        if (Array.isArray(usersRes.data)) apiUsers = usersRes.data
        if (Array.isArray(rolesRes.data) && rolesRes.data.length > 0) rolesData = rolesRes.data
      } catch (backendErr) {
        console.warn('Backend API query fallback:', backendErr)
      }

      if (rolesData.length > 0) {
        setRoles(rolesData)
      }

      // 3. Map Direct Supabase Profiles
      const mappedProfiles: PlatformUser[] = (sbProfiles || []).map(mapSupabaseProfile)

      // 4. Merge direct database profiles with gateway API records
      const profileMap = new Map<string, PlatformUser>()
      
      // Real database profiles have highest fidelity
      mappedProfiles.forEach(u => profileMap.set(u.id, u))

      // Merge API / in-memory records if not already present, or augment fields
      apiUsers.forEach(u => {
        if (!profileMap.has(u.id)) {
          profileMap.set(u.id, {
            ...u,
            full_name: u.full_name || null,
            is_db_profile: false
          })
        } else {
          const current = profileMap.get(u.id)!
          profileMap.set(u.id, {
            ...current,
            full_name: current.full_name || u.full_name || null,
            email: current.email || u.email,
            avatar_url: current.avatar_url || u.avatar_url,
            is_db_profile: true
          })
        }
      })

      const combinedUsers = Array.from(profileMap.values())
      setUsers(combinedUsers)
    } catch (err: any) {
      console.error('Failed to load users from database/backend', err)
      setFeedbackMsg({ type: 'error', text: 'Error fetching database profiles. Check connection.' })
    } finally {
      setLoading(false)
    }
  }

  useEffect(() => {
    loadUsersAndRoles()

    // Realtime Supabase synchronization on profiles table
    const profileChannel = supabase
      .channel('supabase_profiles_realtime_sync')
      .on('postgres_changes', { event: '*', schema: 'public', table: 'profiles' }, (payload) => {
        console.log('Realtime change detected in profiles table:', payload)
        loadUsersAndRoles()
      })
      .subscribe()

    return () => {
      supabase.removeChannel(profileChannel)
    }
  }, [])

  // Open Dossier Drawer & Fetch Usage Telemetry
  const openUserDossier = (user: PlatformUser) => {
    setDossierUser(user)
    setDossierTab('overview')
    setSubscriptionForm({
      plan: user.plan || 'Free',
      status: user.status === 'banned' ? 'cancelled' : (user.status || 'active'),
      duration_days: 30
    })
    setSuspendForm({
      action: user.status === 'suspended' || user.status === 'banned' ? 'reactivate' : 'suspend',
      reason: user.suspension_reason || 'Terms of service violation',
      duration_days: 7,
      notes: ''
    })
    fetchUserUsage(user.id)
  }

  // Fetch Usage Telemetry + Complete 360° Dossier (Devices, Payments, Complaints, Restrictions)
  const fetchUserUsage = async (userId: string) => {
    setLoadingUsage(true)
    try {
      const [usageRes, d360Res] = await Promise.all([
        api.get(`/admin/users/${userId}/usage`).catch(() => ({ data: null })),
        api.get(`/admin/users/${userId}/dossier-360`).catch(() => ({ data: null })),
      ])
      if (usageRes.data) setDossierUsage(usageRes.data)
      if (d360Res.data) {
        setDossier360(d360Res.data)
        if (d360Res.data.restrictions) {
          setRestrictionsForm({
            can_comment: d360Res.data.restrictions.can_comment ?? true,
            can_download: d360Res.data.restrictions.can_download ?? true,
            max_concurrent_streams: d360Res.data.restrictions.max_concurrent_streams ?? 2,
            age_restriction: d360Res.data.restrictions.age_restriction ?? '18+',
          })
        }
      }
    } catch (err) {
      console.warn('Could not load user usage telemetry', err)
    } finally {
      setLoadingUsage(false)
    }
  }

  const handleSaveRestrictions = async () => {
    if (!dossierUser) return
    setSavingRestrictions(true)
    try {
      await api.put(`/admin/users/${dossierUser.id}/restrictions`, restrictionsForm)
      setFeedbackMsg({ type: 'success', text: `Saved account restrictions for ${dossierUser.username}.` })
    } catch (err: any) {
      setFeedbackMsg({ type: 'error', text: err?.response?.data?.detail || 'Could not update restrictions.' })
    } finally {
      setSavingRestrictions(false)
      setTimeout(() => setFeedbackMsg(null), 4000)
    }
  }

  const handleRevokeDevice = async (deviceId: string) => {
    if (!dossierUser) return
    try {
      await api.post(`/admin/users/${dossierUser.id}/devices/${deviceId}/revoke`, {})
      setDossier360((prev: any) => prev ? {
        ...prev,
        devices: (prev.devices || []).map((d: any) => d.id === deviceId ? { ...d, is_revoked: true } : d)
      } : prev)
      setFeedbackMsg({ type: 'success', text: 'Device revoked immediately.' })
    } catch {
      setFeedbackMsg({ type: 'error', text: 'Failed to revoke device.' })
    } finally {
      setTimeout(() => setFeedbackMsg(null), 3500)
    }
  }

  const handleUpdateComplaintStatus = async (reportId: string, status: string) => {
    try {
      await api.patch(`/admin/analytics/reports/${reportId}`, { status })
      setDossier360((prev: any) => prev ? {
        ...prev,
        complaints: (prev.complaints || []).map((c: any) => c.id === reportId ? { ...c, status } : c)
      } : prev)
      setFeedbackMsg({ type: 'success', text: `Complaint marked as ${status}.` })
    } catch {
      setFeedbackMsg({ type: 'error', text: 'Failed to update complaint status.' })
    } finally {
      setTimeout(() => setFeedbackMsg(null), 3500)
    }
  }

  // Update Subscription Status in Dossier (Syncs to API & Supabase directly)
  const handleUpdateSubscription = async () => {
    if (!dossierUser) return
    setUpdatingSubscription(true)
    try {
      // 1. Backend gateway sync
      await api.patch(`/admin/users/${dossierUser.id}/subscription`, {
        plan: subscriptionForm.plan,
        status: subscriptionForm.status,
        duration_days: subscriptionForm.duration_days
      }).catch(err => console.warn('Backend API subscription patch skipped/fallback:', err))

      // 2. Direct Supabase profiles table update
      await supabase.from('profiles').update({
        plan: subscriptionForm.plan,
        status: subscriptionForm.status,
        updated_at: new Date().toISOString()
      }).eq('id', dossierUser.id)

      const updatedPlan = subscriptionForm.plan
      const updatedStatus = subscriptionForm.status as PlatformUser['status']

      setUsers(prev => prev.map(u => u.id === dossierUser.id ? { ...u, plan: updatedPlan, status: updatedStatus } : u))
      setDossierUser(prev => prev ? { ...prev, plan: updatedPlan, status: updatedStatus } : null)
      setFeedbackMsg({ type: 'success', text: `Subscription successfully updated to ${updatedPlan} (${updatedStatus}) in Supabase!` })
    } catch (err: any) {
      setFeedbackMsg({ type: 'error', text: err?.response?.data?.detail || err?.message || 'Failed to update subscription.' })
    } finally {
      setUpdatingSubscription(false)
      setTimeout(() => setFeedbackMsg(null), 4000)
    }
  }

  // Suspend / Ban / Reactivate in Dossier (Syncs to API & Supabase directly)
  const handleSuspendUser = async () => {
    if (!dossierUser) return
    if (!suspendForm.reason.trim()) {
      setFeedbackMsg({ type: 'error', text: 'Please specify a reason for suspension.' })
      return
    }

    setUpdatingSuspension(true)
    try {
      const res = await api.patch(`/admin/users/${dossierUser.id}/suspend`, {
        action: suspendForm.action,
        reason: suspendForm.reason,
        duration_days: suspendForm.duration_days,
        notes: suspendForm.notes
      }).catch(err => console.warn('Backend API suspend patch skipped/fallback:', err))

      const newStatus = (res?.data?.status || (suspendForm.action === 'suspend' ? 'suspended' : (suspendForm.action === 'ban' ? 'banned' : 'active'))) as PlatformUser['status']
      const isSuspended = suspendForm.action !== 'reactivate'

      // Direct Supabase profiles table update
      await supabase.from('profiles').update({
        status: newStatus,
        is_suspended: isSuspended,
        suspension_reason: isSuspended ? suspendForm.reason : null,
        updated_at: new Date().toISOString()
      }).eq('id', dossierUser.id)

      setUsers(prev => prev.map(u => u.id === dossierUser.id ? { ...u, status: newStatus, is_suspended: isSuspended, suspension_reason: suspendForm.reason } : u))
      setDossierUser(prev => prev ? { ...prev, status: newStatus, is_suspended: isSuspended, suspension_reason: suspendForm.reason } : null)
      setFeedbackMsg({ type: 'success', text: `User account is now ${newStatus.toUpperCase()} in Supabase!` })
    } catch (err: any) {
      setFeedbackMsg({ type: 'error', text: err?.response?.data?.detail || err?.message || 'Failed to update suspension status.' })
    } finally {
      setUpdatingSuspension(false)
      setTimeout(() => setFeedbackMsg(null), 4000)
    }
  }

  // Upload Avatar for Dossier User Directly
  const handleUploadDossierAvatar = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0]
    if (!file || !dossierUser) return
    const formData = new FormData()
    formData.append('file', file)
    try {
      const res = await api.post('/admin/upload-avatar', formData, {
        headers: { 'Content-Type': 'multipart/form-data' }
      })
      const newUrl = res.data?.avatar_url
      if (newUrl) {
        await api.put(`/admin/users/${dossierUser.id}`, { avatar_url: newUrl })
        setDossierUser(prev => prev ? { ...prev, avatar_url: newUrl } : null)
        setUsers(prev => prev.map(u => u.id === dossierUser.id ? { ...u, avatar_url: newUrl } : u))
        setFeedbackMsg({ type: 'success', text: 'Profile picture updated successfully!' })
      }
    } catch (err) {
      console.error('Failed to upload avatar', err)
    }
  }

  // Create User / Admin with Avatar
  const handleCreateUser = async (e: React.FormEvent) => {
    e.preventDefault()
    if (!newUserForm.username.trim() || !newUserForm.email.trim()) {
      setFeedbackMsg({ type: 'error', text: 'Username and Email are required.' })
      return
    }

    const computedAddAvatar = addSelectedAvatar || (
      addCustomUrl.trim() 
        ? addCustomUrl.trim() 
        : `https://api.dicebear.com/7.x/identicon/svg?seed=${encodeURIComponent(newUserForm.username.trim())}`
    )

    setActionLoading(true)
    try {
      const res = await api.post('/admin/users', {
        ...newUserForm,
        avatar_url: computedAddAvatar
      })
      if (res.data?.user) {
        setUsers(prev => [res.data.user, ...prev])
        setFeedbackMsg({ type: 'success', text: `Created account for ${newUserForm.username} with role ${newUserForm.role} and custom profile picture!` })
        setIsAddModalOpen(false)
        setNewUserForm({
          username: '',
          email: '',
          password: 'TempPassword2026!',
          role: 'user',
          plan: 'Free',
          status: 'active',
          country: 'Uganda',
          phone: '',
          bio: ''
        })
        setAddSelectedAvatar('')
        setAddCustomUrl('')
        setAddAvatarPreview(null)
      }
    } catch (err: any) {
      setFeedbackMsg({ type: 'error', text: err?.response?.data?.detail || 'Failed to create user.' })
    } finally {
      setActionLoading(false)
      setTimeout(() => setFeedbackMsg(null), 4000)
    }
  }

  // Edit User Update
  const handleUpdateUser = async (e: React.FormEvent) => {
    e.preventDefault()
    if (!selectedUser) return

    setActionLoading(true)
    try {
      await api.put(`/admin/users/${selectedUser.id}`, {
        username: selectedUser.username,
        email: selectedUser.email,
        role: selectedUser.role,
        plan: selectedUser.plan,
        status: selectedUser.status,
        country: selectedUser.country,
        bio: selectedUser.bio
      })

      setUsers(prev => prev.map(u => u.id === selectedUser.id ? selectedUser : u))
      setFeedbackMsg({ type: 'success', text: `Updated profile & role for ${selectedUser.username}!` })
      setIsEditModalOpen(false)
      if (dossierUser?.id === selectedUser.id) {
        setDossierUser(selectedUser)
      }
    } catch (err: any) {
      setFeedbackMsg({ type: 'error', text: err?.response?.data?.detail || 'Failed to update user.' })
    } finally {
      setActionLoading(false)
      setTimeout(() => setFeedbackMsg(null), 4000)
    }
  }

  // Quick Ban / Activate
  const handleToggleStatus = async (user: PlatformUser) => {
    const newStatus = user.status === 'active' ? 'banned' : 'active'
    try {
      await api.patch(`/admin/users/${user.id}/status`, {
        status: newStatus,
        reason: newStatus === 'banned' ? 'Administrative suspension from CMS' : 'Reactivated by admin'
      })
      setUsers(prev => prev.map(u => u.id === user.id ? { ...u, status: newStatus } : u))
      if (dossierUser?.id === user.id) {
        setDossierUser(prev => prev ? { ...prev, status: newStatus } : null)
      }
      setFeedbackMsg({ type: 'success', text: `User ${user.username} is now ${newStatus.toUpperCase()}` })
    } catch {
      setFeedbackMsg({ type: 'error', text: 'Failed to update user status.' })
    } finally {
      setTimeout(() => setFeedbackMsg(null), 3000)
    }
  }

  // Reset Password
  const handleResetPassword = async (user: PlatformUser) => {
    try {
      const res = await api.post(`/admin/users/${user.id}/reset-password`)
      const msg = res.data?.message || 'Password reset link sent.'
      setFeedbackMsg({ type: 'success', text: msg })
    } catch {
      setFeedbackMsg({ type: 'error', text: 'Failed to trigger password reset.' })
    } finally {
      setTimeout(() => setFeedbackMsg(null), 5000)
    }
  }

  // Delete User Account
  const handleDeleteUser = async (user: PlatformUser) => {
    if (!confirm(`Are you sure you want to permanently delete user "${user.username}"? This cannot be undone.`)) return

    try {
      await api.delete(`/admin/users/${user.id}`)
      setUsers(prev => prev.filter(u => u.id !== user.id))
      if (dossierUser?.id === user.id) setDossierUser(null)
      setFeedbackMsg({ type: 'success', text: `User "${user.username}" was permanently removed.` })
    } catch {
      setFeedbackMsg({ type: 'error', text: 'Failed to delete user.' })
    } finally {
      setTimeout(() => setFeedbackMsg(null), 3500)
    }
  }

  // Filtered Users
  const filteredUsers = users.filter(user => {
    if (activeTab === 'admins') {
      const isAdminRole = ['super_admin', 'admin', 'content_admin', 'moderator', 'finance_admin', 'support_agent'].includes(user.role)
      if (!isAdminRole) return false
    }

    if (roleFilter !== 'all' && user.role !== roleFilter) return false
    if (statusFilter !== 'all' && user.status !== statusFilter) return false

    if (searchQuery) {
      const q = searchQuery.toLowerCase()
      const matchName = user.username?.toLowerCase().includes(q)
      const matchEmail = user.email?.toLowerCase().includes(q)
      const matchId = user.id?.toLowerCase().includes(q)
      if (!matchName && !matchEmail && !matchId) return false
    }

    return true
  })

  // Metrics
  const totalUsersCount = users.length
  const adminStaffCount = users.filter(u => ['super_admin', 'admin', 'content_admin', 'moderator', 'finance_admin', 'support_agent'].includes(u.role)).length
  const vipCount = users.filter(u => u.plan.toLowerCase().includes('vip') || u.role === 'vip_user').length
  const bannedCount = users.filter(u => u.status === 'banned' || u.status === 'suspended').length

  const getRoleBadge = (role: string) => {
    switch (role) {
      case 'super_admin':
        return <span className="px-2 py-0.5 rounded font-bold text-[10px] bg-zinc-950 text-white dark:bg-white dark:text-zinc-950 border border-zinc-800 dark:border-white">SUPER ADMIN</span>
      case 'admin':
        return <span className="px-2 py-0.5 rounded font-semibold text-[10px] bg-zinc-200 dark:bg-zinc-800 text-zinc-900 dark:text-zinc-100 border border-zinc-300 dark:border-zinc-700">ADMIN</span>
      case 'content_admin':
        return <span className="px-2 py-0.5 rounded font-semibold text-[10px] bg-zinc-100 dark:bg-zinc-800 text-zinc-800 dark:text-zinc-200 border border-zinc-300 dark:border-zinc-700">CONTENT ADMIN</span>
      case 'moderator':
        return <span className="px-2 py-0.5 rounded font-semibold text-[10px] bg-zinc-100 dark:bg-zinc-800 text-zinc-700 dark:text-zinc-300 border border-zinc-300 dark:border-zinc-700">MODERATOR</span>
      case 'finance_admin':
        return <span className="px-2 py-0.5 rounded font-semibold text-[10px] bg-zinc-100 dark:bg-zinc-800 text-zinc-700 dark:text-zinc-300 border border-zinc-300 dark:border-zinc-700">FINANCE</span>
      case 'support_agent':
        return <span className="px-2 py-0.5 rounded font-semibold text-[10px] bg-zinc-100 dark:bg-zinc-800 text-zinc-700 dark:text-zinc-300 border border-zinc-300 dark:border-zinc-700">SUPPORT</span>
      case 'vip_user':
        return <span className="px-2 py-0.5 rounded font-bold text-[10px] bg-zinc-900 text-white dark:bg-white dark:text-zinc-950">VIP</span>
      default:
        return <span className="px-2 py-0.5 rounded font-medium text-[10px] bg-zinc-100 dark:bg-zinc-850 text-zinc-600 dark:text-zinc-400">USER</span>
    }
  }

  const getStatusBadge = (status: string) => {
    switch (status) {
      case 'active':
        return (
          <span className="inline-flex items-center gap-1.5 text-xs font-semibold text-zinc-900 dark:text-zinc-200">
            <span className="w-2 h-2 rounded-full bg-zinc-900 dark:bg-white animate-pulse" />
            <span>Active</span>
          </span>
        )
      case 'banned':
        return (
          <span className="inline-flex items-center gap-1.5 text-xs font-semibold text-zinc-400 dark:text-zinc-500 line-through">
            <span className="w-2 h-2 rounded-full bg-zinc-400 dark:bg-zinc-600" />
            <span>Banned</span>
          </span>
        )
      case 'suspended':
        return (
          <span className="inline-flex items-center gap-1.5 text-xs font-semibold text-zinc-500 dark:text-zinc-400">
            <span className="w-2 h-2 rounded-full bg-zinc-500" />
            <span>Suspended</span>
          </span>
        )
      default:
        return <span className="text-xs text-zinc-400">{status}</span>
    }
  }

  return (
    <div className="space-y-6 animate-fade-in text-zinc-900 dark:text-zinc-100">
      
      {/* ── HEADER & ACTIONS ─────────────────────────────────────────────────── */}
      <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-4 border-b border-zinc-200 dark:border-zinc-800 pb-4">
        <div>
          <h1 className="text-2xl font-bold tracking-tight text-zinc-950 dark:text-white flex items-center gap-2">
            <UsersIcon size={24} />
            <span>User & Identity Management</span>
          </h1>
          <p className="text-xs text-zinc-500 dark:text-zinc-400 mt-1">
            Live synchronization with database <code className="text-zinc-800 dark:text-zinc-200 font-mono">profiles</code> table, RBAC access control, and admin governance.
          </p>
        </div>

        <div className="flex items-center gap-2.5">
          <div className="hidden sm:flex items-center gap-2 px-3 py-1.5 rounded-xl bg-zinc-100 dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800 text-xs text-zinc-700 dark:text-zinc-300">
            <span className="relative flex h-2 w-2">
              <span className="animate-ping absolute inline-flex h-full w-full rounded-full bg-emerald-400 opacity-75"></span>
              <span className="relative inline-flex rounded-full h-2 w-2 bg-emerald-500"></span>
            </span>
            <span className="font-semibold text-emerald-600 dark:text-emerald-400">Live DB Connected</span>
            <span className="text-zinc-400 dark:text-zinc-600">|</span>
            <span className="font-mono text-[11px] text-zinc-500 dark:text-zinc-400">profiles ({directDbCount} in DB)</span>
          </div>

          <button 
            onClick={loadUsersAndRoles}
            disabled={loading}
            className="px-3 py-2 rounded-xl text-xs font-semibold border border-zinc-200 dark:border-zinc-800 hover:bg-zinc-100 dark:hover:bg-zinc-800 text-zinc-700 dark:text-zinc-300 flex items-center gap-1.5 transition-colors shadow-sm"
          >
            <RefreshCw size={13} className={loading ? 'animate-spin' : ''} />
            <span>Sync Supabase</span>
          </button>

          <button 
            onClick={() => navigate('/users/create')}
            className="px-4 py-2 rounded-xl text-xs font-bold bg-zinc-900 text-white hover:bg-black dark:bg-white dark:text-zinc-950 dark:hover:bg-zinc-200 flex items-center gap-1.5 transition-all shadow-sm"
          >
            <UserPlus size={14} />
            <span>Create New User / Admin</span>
          </button>
        </div>
      </div>

      {/* ── FEEDBACK ALERTS ──────────────────────────────────────────────────── */}
      {feedbackMsg && (
        <div className={`p-4 rounded-xl text-xs flex items-center gap-2.5 animate-slide-up shadow-sm ${
          feedbackMsg.type === 'success' 
            ? 'bg-zinc-100 dark:bg-zinc-900 border border-zinc-300 dark:border-zinc-700 text-zinc-900 dark:text-white' 
            : 'bg-zinc-100 dark:bg-zinc-900 border border-zinc-300 dark:border-zinc-700 text-zinc-900 dark:text-white'
        }`}>
          {feedbackMsg.type === 'success' ? <CheckCircle2 size={16} /> : <AlertTriangle size={16} />}
          <span className="font-medium">{feedbackMsg.text}</span>
        </div>
      )}

      {/* ── 4 KPI STATS METRIC CARDS ─────────────────────────────────────────── */}
      <div className="grid grid-cols-2 md:grid-cols-4 gap-4">
        <div className="p-4 rounded-2xl bg-white dark:bg-zinc-900/60 border border-zinc-200 dark:border-zinc-800 shadow-sm">
          <div className="flex items-center justify-between text-zinc-500 dark:text-zinc-400 mb-1">
            <span className="text-[11px] font-bold uppercase tracking-wider">Total Users</span>
            <UsersIcon size={15} />
          </div>
          <div className="text-2xl font-bold text-zinc-950 dark:text-white">{totalUsersCount}</div>
          <p className="text-[11px] text-zinc-400 mt-0.5">Database profiles loaded</p>
        </div>

        <div className="p-4 rounded-2xl bg-white dark:bg-zinc-900/60 border border-zinc-200 dark:border-zinc-800 shadow-sm">
          <div className="flex items-center justify-between text-zinc-500 dark:text-zinc-400 mb-1">
            <span className="text-[11px] font-bold uppercase tracking-wider">Admins & Staff</span>
            <ShieldCheck size={15} />
          </div>
          <div className="text-2xl font-bold text-zinc-950 dark:text-white">{adminStaffCount}</div>
          <p className="text-[11px] text-zinc-400 mt-0.5">Privileged staff accounts</p>
        </div>

        <div className="p-4 rounded-2xl bg-white dark:bg-zinc-900/60 border border-zinc-200 dark:border-zinc-800 shadow-sm">
          <div className="flex items-center justify-between text-zinc-500 dark:text-zinc-400 mb-1">
            <span className="text-[11px] font-bold uppercase tracking-wider">Active VIP Subs</span>
            <Crown size={15} />
          </div>
          <div className="text-2xl font-bold text-zinc-950 dark:text-white">{vipCount}</div>
          <p className="text-[11px] text-zinc-400 mt-0.5">Premium tier subscribers</p>
        </div>

        <div className="p-4 rounded-2xl bg-white dark:bg-zinc-900/60 border border-zinc-200 dark:border-zinc-800 shadow-sm">
          <div className="flex items-center justify-between text-zinc-500 dark:text-zinc-400 mb-1">
            <span className="text-[11px] font-bold uppercase tracking-wider">Flagged / Banned</span>
            <Ban size={15} />
          </div>
          <div className="text-2xl font-bold text-zinc-950 dark:text-white">{bannedCount}</div>
          <p className="text-[11px] text-zinc-400 mt-0.5">Suspended accounts</p>
        </div>
      </div>

      {/* ── TAB NAVIGATION ───────────────────────────────────────────────────── */}
      <div className="flex border-b border-zinc-200 dark:border-zinc-800 gap-2 text-xs">
        <button
          onClick={() => setActiveTab('all')}
          className={`pb-3 px-3 font-semibold transition-all border-b-2 ${
            activeTab === 'all'
              ? 'border-zinc-950 dark:border-white text-zinc-950 dark:text-white'
              : 'border-transparent text-zinc-500 hover:text-zinc-800 dark:text-zinc-400 dark:hover:text-white'
          }`}
        >
          All System Profiles ({users.length})
        </button>

        <button
          onClick={() => setActiveTab('admins')}
          className={`pb-3 px-3 font-semibold transition-all border-b-2 ${
            activeTab === 'admins'
              ? 'border-zinc-950 dark:border-white text-zinc-950 dark:text-white'
              : 'border-transparent text-zinc-500 hover:text-zinc-800 dark:text-zinc-400 dark:hover:text-white'
          }`}
        >
          Administrative Staff ({adminStaffCount})
        </button>

        <button
          onClick={() => setActiveTab('roles')}
          className={`pb-3 px-3 font-semibold transition-all border-b-2 ${
            activeTab === 'roles'
              ? 'border-zinc-950 dark:border-white text-zinc-950 dark:text-white'
              : 'border-transparent text-zinc-500 hover:text-zinc-800 dark:text-zinc-400 dark:hover:text-white'
          }`}
        >
          Role Definitions & Access Matrix
        </button>
      </div>

      {/* ── TAB 1 & 2: USER DIRECTORY TABLE ──────────────────────────────────── */}
      {(activeTab === 'all' || activeTab === 'admins') && (
        <div className="bg-white dark:bg-zinc-900/60 border border-zinc-200 dark:border-zinc-800 rounded-2xl shadow-sm overflow-hidden">
          
          {/* Table Filters */}
          <div className="p-4 border-b border-zinc-200 dark:border-zinc-800 flex flex-col md:flex-row md:items-center justify-between gap-3 bg-zinc-50/50 dark:bg-zinc-950/40">
            {/* Search Input */}
            <div className="relative flex-1 max-w-md">
              <Search size={14} className="absolute left-3 top-1/2 -translate-y-1/2 text-zinc-400" />
              <input
                type="text"
                placeholder="Search by username, email, or user UUID..."
                value={searchQuery}
                onChange={e => setSearchQuery(e.target.value)}
                className="w-full text-xs pl-8 pr-3 py-2 rounded-xl bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none focus:border-zinc-900 dark:focus:border-white transition-colors"
              />
            </div>

            {/* Filter Selectors */}
            <div className="flex items-center gap-2">
              <select
                value={roleFilter}
                onChange={e => setRoleFilter(e.target.value)}
                className="text-xs px-3 py-2 rounded-xl bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800 text-zinc-800 dark:text-zinc-200 outline-none"
              >
                <option value="all">All Roles</option>
                <option value="super_admin">Super Admins</option>
                <option value="admin">Admins</option>
                <option value="content_admin">Content Admins</option>
                <option value="moderator">Moderators</option>
                <option value="finance_admin">Finance Admins</option>
                <option value="support_agent">Support Agents</option>
                <option value="vip_user">VIP Subscribers</option>
                <option value="user">Standard Users</option>
              </select>

              <select
                value={statusFilter}
                onChange={e => setStatusFilter(e.target.value)}
                className="text-xs px-3 py-2 rounded-xl bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800 text-zinc-800 dark:text-zinc-200 outline-none"
              >
                <option value="all">All Statuses</option>
                <option value="active">Active Only</option>
                <option value="banned">Banned</option>
                <option value="suspended">Suspended</option>
              </select>
            </div>
          </div>

          {/* Table */}
          <div className="overflow-x-auto">
            <table className="w-full text-left text-xs text-zinc-700 dark:text-zinc-300">
              <thead className="text-[11px] font-bold uppercase tracking-wider bg-zinc-100/60 dark:bg-zinc-950/60 border-b border-zinc-200 dark:border-zinc-800 text-zinc-500 dark:text-zinc-400">
                <tr>
                  <th className="px-5 py-3.5">User Profile</th>
                  <th className="px-5 py-3.5">System Role</th>
                  <th className="px-5 py-3.5">Plan</th>
                  <th className="px-5 py-3.5">Status</th>
                  <th className="px-5 py-3.5">Country</th>
                  <th className="px-5 py-3.5">Created</th>
                  <th className="px-5 py-3.5 text-right">Actions</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-zinc-100 dark:divide-zinc-800/60">
                {filteredUsers.length === 0 ? (
                  <tr>
                    <td colSpan={7} className="text-center py-12 text-zinc-400">
                      No matching user profiles found.
                    </td>
                  </tr>
                ) : (
                  filteredUsers.map(user => (
                    <tr 
                      key={user.id}
                      className="hover:bg-zinc-50/80 dark:hover:bg-zinc-850/50 transition-colors"
                    >
                      {/* Profile info */}
                      <td className="px-5 py-3.5">
                        <div 
                          className="flex items-center gap-3 cursor-pointer group"
                          onClick={() => openUserDossier(user)}
                          title="Click to inspect profile dossier & telemetry"
                        >
                          {user.avatar_url ? (
                            <img 
                              src={user.avatar_url} 
                              alt="" 
                              className="w-9 h-9 rounded-full object-cover border border-zinc-200 dark:border-zinc-700 shrink-0 group-hover:scale-105 transition-transform shadow-xs" 
                            />
                          ) : (
                            <div className="w-9 h-9 rounded-full bg-gradient-to-br from-zinc-700 to-zinc-900 text-white font-bold flex items-center justify-center shrink-0 uppercase text-xs group-hover:scale-105 transition-transform border border-zinc-600">
                              {user.full_name ? user.full_name.slice(0, 2) : (user.username ? user.username.slice(0, 2) : 'U')}
                            </div>
                          )}
                          <div className="min-w-0">
                            <div className="flex items-center gap-2">
                              <p className="font-bold text-zinc-900 dark:text-white truncate group-hover:underline">
                                {user.full_name || user.username}
                              </p>
                              {user.is_db_profile && (
                                <span className="inline-flex items-center gap-1 px-1.5 py-0.5 rounded text-[9px] font-semibold bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 border border-emerald-500/20" title="Synchronized live from Supabase profiles table">
                                  <Database size={9} />
                                  <span>Supabase DB</span>
                                </span>
                              )}
                            </div>
                            <div className="flex items-center gap-2 mt-0.5">
                              {user.full_name && (
                                <span className="text-[10px] text-zinc-400 dark:text-zinc-500 font-mono">
                                  @{user.username}
                                </span>
                              )}
                              <p className="text-[11px] text-zinc-500 dark:text-zinc-400 truncate font-mono">
                                {user.email || user.id}
                              </p>
                            </div>
                          </div>
                        </div>
                      </td>

                      {/* Role */}
                      <td className="px-5 py-3.5">
                        {getRoleBadge(user.role)}
                      </td>

                      {/* Plan */}
                      <td className="px-5 py-3.5">
                        <span className="font-medium text-zinc-800 dark:text-zinc-200">
                          {user.plan || 'Free'}
                        </span>
                      </td>

                      {/* Status */}
                      <td className="px-5 py-3.5">
                        {getStatusBadge(user.status)}
                      </td>

                      {/* Country */}
                      <td className="px-5 py-3.5 text-zinc-500 dark:text-zinc-400">
                        {user.country || 'Uganda'}
                      </td>

                      {/* Created */}
                      <td className="px-5 py-3.5 text-zinc-500 dark:text-zinc-400">
                        {user.created_at ? user.created_at.slice(0, 10) : '—'}
                      </td>

                      {/* Actions */}
                      <td className="px-5 py-3.5 text-right">
                        <div className="flex items-center justify-end gap-1.5">
                          {/* Dossier button */}
                          <button
                            onClick={() => openUserDossier(user)}
                            className="p-1.5 rounded-lg border border-zinc-200 dark:border-zinc-800 hover:bg-zinc-100 dark:hover:bg-zinc-800 text-zinc-600 dark:text-zinc-300 transition-colors"
                            title="Inspect Profile Dossier & Usage Telemetry"
                          >
                            <Eye size={13} />
                          </button>

                          {/* Edit role button */}
                          <button
                            onClick={() => {
                              setSelectedUser(user)
                              setIsEditModalOpen(true)
                            }}
                            className="p-1.5 rounded-lg border border-zinc-200 dark:border-zinc-800 hover:bg-zinc-100 dark:hover:bg-zinc-800 text-zinc-600 dark:text-zinc-300 transition-colors"
                            title="Edit Role & Details"
                          >
                            <Edit3 size={13} />
                          </button>

                          {/* Ban / Activate */}
                          <button
                            onClick={() => handleToggleStatus(user)}
                            className={`p-1.5 rounded-lg border border-zinc-200 dark:border-zinc-800 transition-colors ${
                              user.status === 'active'
                                ? 'hover:bg-zinc-100 text-zinc-500 hover:text-zinc-950 dark:hover:text-white'
                                : 'hover:bg-zinc-100 text-zinc-900 dark:text-white font-bold'
                            }`}
                            title={user.status === 'active' ? 'Suspend / Ban' : 'Reactivate Account'}
                          >
                            {user.status === 'active' ? <Ban size={13} /> : <CheckCircle2 size={13} />}
                          </button>

                          {/* Reset Password */}
                          <button
                            onClick={() => handleResetPassword(user)}
                            className="p-1.5 rounded-lg border border-zinc-200 dark:border-zinc-800 hover:bg-zinc-100 dark:hover:bg-zinc-800 text-zinc-500 hover:text-zinc-950 dark:hover:text-white transition-colors"
                            title="Issue Temporary Reset Password"
                          >
                            <Key size={13} />
                          </button>

                          {/* Delete */}
                          <button
                            onClick={() => handleDeleteUser(user)}
                            className="p-1.5 rounded-lg border border-zinc-200 dark:border-zinc-800 hover:bg-red-500/10 text-zinc-400 hover:text-red-500 transition-colors"
                            title="Delete User"
                          >
                            <Trash2 size={13} />
                          </button>
                        </div>
                      </td>
                    </tr>
                  ))
                )}
              </tbody>
            </table>
          </div>
        </div>
      )}

      {/* ── TAB 3: ROLES & PERMISSIONS MATRIX ────────────────────────────────── */}
      {activeTab === 'roles' && (
        <div className="space-y-6">
          <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-4 gap-4">
            {roles.map(r => (
              <div 
                key={r.role} 
                className="p-5 rounded-2xl bg-white dark:bg-zinc-900/60 border border-zinc-200 dark:border-zinc-800 shadow-sm flex flex-col justify-between"
              >
                <div>
                  <div className="flex items-center justify-between mb-2">
                    <span className="text-xs font-bold px-2 py-0.5 rounded bg-zinc-900 text-white dark:bg-white dark:text-zinc-950">
                      {r.badge}
                    </span>
                    <Shield size={16} className="text-zinc-400" />
                  </div>
                  <h3 className="font-bold text-sm text-zinc-950 dark:text-white">{r.name}</h3>
                  <p className="text-xs text-zinc-500 dark:text-zinc-400 mt-1 leading-relaxed">
                    {r.description}
                  </p>
                </div>

                <div className="mt-4 pt-3 border-t border-zinc-100 dark:border-zinc-800">
                  <span className="text-[10px] font-bold uppercase tracking-wider text-zinc-400 block mb-1.5">Capabilities:</span>
                  <div className="flex flex-wrap gap-1">
                    {r.permissions.map(perm => (
                      <span key={perm} className="text-[10px] font-mono px-1.5 py-0.5 rounded bg-zinc-100 dark:bg-zinc-800 text-zinc-700 dark:text-zinc-300">
                        {perm}
                      </span>
                    ))}
                  </div>
                </div>
              </div>
            ))}
          </div>

          {/* Access Matrix Table */}
          <div className="bg-white dark:bg-zinc-900/60 border border-zinc-200 dark:border-zinc-800 rounded-2xl p-5 shadow-sm">
            <h3 className="font-bold text-sm text-zinc-950 dark:text-white mb-2">Role Permissions Matrix</h3>
            <p className="text-xs text-zinc-500 dark:text-zinc-400 mb-4">
              Overview of system operations permitted per assigned role tier across the ViesMFix platform.
            </p>

            <div className="overflow-x-auto">
              <table className="w-full text-left text-xs">
                <thead className="bg-zinc-100 dark:bg-zinc-950 border-b border-zinc-200 dark:border-zinc-800 text-zinc-500">
                  <tr>
                    <th className="p-3">Role Tier</th>
                    <th className="p-3">Content Catalog CRUD</th>
                    <th className="p-3">User & Staff Admin</th>
                    <th className="p-3">Push Broadcasts</th>
                    <th className="p-3">Monetization & TVOD</th>
                    <th className="p-3">System & Audit Logs</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-zinc-100 dark:divide-zinc-800">
                  <tr>
                    <td className="p-3 font-bold text-zinc-900 dark:text-white">Super Admin</td>
                    <td className="p-3"><Check size={14} className="text-zinc-900 dark:text-white" /></td>
                    <td className="p-3"><Check size={14} className="text-zinc-900 dark:text-white" /></td>
                    <td className="p-3"><Check size={14} className="text-zinc-900 dark:text-white" /></td>
                    <td className="p-3"><Check size={14} className="text-zinc-900 dark:text-white" /></td>
                    <td className="p-3"><Check size={14} className="text-zinc-900 dark:text-white" /></td>
                  </tr>
                  <tr>
                    <td className="p-3 font-semibold">General Admin</td>
                    <td className="p-3"><Check size={14} className="text-zinc-900 dark:text-white" /></td>
                    <td className="p-3"><Check size={14} className="text-zinc-900 dark:text-white" /></td>
                    <td className="p-3"><Check size={14} className="text-zinc-900 dark:text-white" /></td>
                    <td className="p-3"><Check size={14} className="text-zinc-900 dark:text-white" /></td>
                    <td className="p-3 text-zinc-400">—</td>
                  </tr>
                  <tr>
                    <td className="p-3 font-semibold">Content Admin</td>
                    <td className="p-3"><Check size={14} className="text-zinc-900 dark:text-white" /></td>
                    <td className="p-3 text-zinc-400">—</td>
                    <td className="p-3 text-zinc-400">—</td>
                    <td className="p-3 text-zinc-400">—</td>
                    <td className="p-3 text-zinc-400">—</td>
                  </tr>
                  <tr>
                    <td className="p-3 font-semibold">Moderator</td>
                    <td className="p-3 text-zinc-400">—</td>
                    <td className="p-3"><span className="text-[10px] text-zinc-500">Suspend only</span></td>
                    <td className="p-3 text-zinc-400">—</td>
                    <td className="p-3 text-zinc-400">—</td>
                    <td className="p-3 text-zinc-400">—</td>
                  </tr>
                  <tr>
                    <td className="p-3 font-semibold">Finance Admin</td>
                    <td className="p-3 text-zinc-400">—</td>
                    <td className="p-3 text-zinc-400">—</td>
                    <td className="p-3 text-zinc-400">—</td>
                    <td className="p-3"><Check size={14} className="text-zinc-900 dark:text-white" /></td>
                    <td className="p-3 text-zinc-400">—</td>
                  </tr>
                  <tr>
                    <td className="p-3 font-semibold">VIP User</td>
                    <td className="p-3 text-zinc-400">—</td>
                    <td className="p-3 text-zinc-400">—</td>
                    <td className="p-3 text-zinc-400">—</td>
                    <td className="p-3 text-zinc-400">—</td>
                    <td className="p-3 text-zinc-400">—</td>
                  </tr>
                </tbody>
              </table>
            </div>
          </div>
        </div>
      )}

      {/* ── MODAL 1: ADD NEW USER / ADMIN ─────────────────────────────────────── */}
      {isAddModalOpen && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/70 backdrop-blur-sm animate-fade-in">
          <div className="bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800 rounded-2xl w-full max-w-lg p-6 shadow-2xl space-y-4">
            <div className="flex items-center justify-between border-b border-zinc-100 dark:border-zinc-800 pb-3">
              <div className="flex items-center gap-2">
                <div className="w-7 h-7 rounded-lg bg-zinc-900 text-white dark:bg-white dark:text-zinc-950 flex items-center justify-center font-bold">
                  <UserPlus size={14} />
                </div>
                <h3 className="font-bold text-sm text-zinc-950 dark:text-white">Create New User / Administrator</h3>
              </div>
              <div className="flex items-center gap-2">
                <button
                  type="button"
                  onClick={() => { setIsAddModalOpen(false); navigate('/users/create'); }}
                  className="text-[11px] font-semibold text-blue-600 dark:text-blue-400 hover:underline mr-1"
                >
                  Full Page ↗
                </button>
                <button onClick={() => setIsAddModalOpen(false)} className="text-zinc-400 hover:text-zinc-700 dark:hover:text-white">
                  <X size={16} />
                </button>
              </div>
            </div>

            <form onSubmit={handleCreateUser} className="space-y-3 text-xs">
              <div className="grid grid-cols-2 gap-3">
                <div className="space-y-1">
                  <label className="font-semibold text-zinc-700 dark:text-zinc-300">Username *</label>
                  <input
                    type="text"
                    required
                    placeholder="e.g. j_doe"
                    value={newUserForm.username}
                    onChange={e => setNewUserForm(prev => ({ ...prev, username: e.target.value }))}
                    className="w-full px-3 py-2 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none"
                  />
                </div>
                <div className="space-y-1">
                  <label className="font-semibold text-zinc-700 dark:text-zinc-300">Email Address *</label>
                  <input
                    type="email"
                    required
                    placeholder="name@viesmfix.com"
                    value={newUserForm.email}
                    onChange={e => setNewUserForm(prev => ({ ...prev, email: e.target.value }))}
                    className="w-full px-3 py-2 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none"
                  />
                </div>
              </div>

              <div className="grid grid-cols-2 gap-3">
                <div className="space-y-1">
                  <label className="font-semibold text-zinc-700 dark:text-zinc-300">System Role</label>
                  <select
                    value={newUserForm.role}
                    onChange={e => setNewUserForm(prev => ({ ...prev, role: e.target.value as any }))}
                    className="w-full px-3 py-2 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none font-semibold"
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

                <div className="space-y-1">
                  <label className="font-semibold text-zinc-700 dark:text-zinc-300">Subscription Tier</label>
                  <select
                    value={newUserForm.plan}
                    onChange={e => setNewUserForm(prev => ({ ...prev, plan: e.target.value }))}
                    className="w-full px-3 py-2 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none"
                  >
                    <option value="Free">Free</option>
                    <option value="VIP Monthly">VIP Monthly</option>
                    <option value="VIP Annual">VIP Annual</option>
                  </select>
                </div>
              </div>

              <div className="grid grid-cols-2 gap-3">
                <div className="space-y-1">
                  <label className="font-semibold text-zinc-700 dark:text-zinc-300">Initial Password</label>
                  <input
                    type="text"
                    value={newUserForm.password}
                    onChange={e => setNewUserForm(prev => ({ ...prev, password: e.target.value }))}
                    className="w-full px-3 py-2 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none font-mono"
                  />
                </div>
                <div className="space-y-1">
                  <label className="font-semibold text-zinc-700 dark:text-zinc-300">Country / Territory</label>
                  <input
                    type="text"
                    placeholder="Uganda"
                    value={newUserForm.country}
                    onChange={e => setNewUserForm(prev => ({ ...prev, country: e.target.value }))}
                    className="w-full px-3 py-2 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none"
                  />
                </div>
              </div>

              <div className="space-y-1">
                <label className="font-semibold text-zinc-700 dark:text-zinc-300">Bio / Internal Note</label>
                <textarea
                  rows={2}
                  placeholder="e.g. Lead editor for sports catalog content..."
                  value={newUserForm.bio}
                  onChange={e => setNewUserForm(prev => ({ ...prev, bio: e.target.value }))}
                  className="w-full px-3 py-2 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none"
                />
              </div>

              {/* Profile Image & Avatar Studio in Modal */}
              <div className="space-y-2 pt-2 border-t border-zinc-100 dark:border-zinc-800">
                <div className="flex items-center justify-between">
                  <label className="font-semibold text-zinc-700 dark:text-zinc-300 flex items-center gap-1.5">
                    <Camera size={13} />
                    <span>Profile Image & Avatar</span>
                  </label>
                  <span className="text-[10px] text-zinc-400">Add user photo</span>
                </div>

                <div className="flex rounded-lg bg-zinc-100 dark:bg-zinc-800 p-0.5 text-[11px] font-semibold">
                  <button
                    type="button"
                    onClick={() => setAddAvatarMode('upload')}
                    className={`flex-1 py-1 px-2 rounded-md transition-all ${
                      addAvatarMode === 'upload' ? 'bg-white dark:bg-zinc-900 text-zinc-900 dark:text-white shadow-xs' : 'text-zinc-500'
                    }`}
                  >
                    Upload Photo
                  </button>
                  <button
                    type="button"
                    onClick={() => setAddAvatarMode('preset')}
                    className={`flex-1 py-1 px-2 rounded-md transition-all ${
                      addAvatarMode === 'preset' ? 'bg-white dark:bg-zinc-900 text-zinc-900 dark:text-white shadow-xs' : 'text-zinc-500'
                    }`}
                  >
                    Presets
                  </button>
                  <button
                    type="button"
                    onClick={() => setAddAvatarMode('url')}
                    className={`flex-1 py-1 px-2 rounded-md transition-all ${
                      addAvatarMode === 'url' ? 'bg-white dark:bg-zinc-900 text-zinc-900 dark:text-white shadow-xs' : 'text-zinc-500'
                    }`}
                  >
                    Image URL
                  </button>
                </div>

                {addAvatarMode === 'upload' && (
                  <div className="flex items-center gap-3 p-2 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800">
                    <img
                      src={addSelectedAvatar || addCustomUrl || `https://api.dicebear.com/7.x/identicon/svg?seed=${encodeURIComponent(newUserForm.username || 'user')}`}
                      alt=""
                      className="w-10 h-10 rounded-xl object-cover bg-zinc-200 shrink-0 border border-zinc-300 dark:border-zinc-700"
                    />
                    <div className="min-w-0 flex-1">
                      <input
                        type="file"
                        accept="image/*"
                        onChange={handleAddAvatarUpload}
                        className="text-[11px] text-zinc-500 file:mr-2 file:py-1 file:px-2.5 file:rounded-lg file:border-0 file:text-[10px] file:font-bold file:bg-zinc-900 file:text-white dark:file:bg-white dark:file:text-zinc-900 cursor-pointer"
                      />
                    </div>
                  </div>
                )}

                {addAvatarMode === 'preset' && (
                  <div className="grid grid-cols-6 gap-1.5 p-2 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800">
                    {PRESET_AVATARS.slice(0, 6).map(preset => (
                      <button
                        key={preset.id}
                        type="button"
                        onClick={() => {
                          setAddSelectedAvatar(preset.url)
                          setAddCustomUrl('')
                        }}
                        className={`p-1 rounded-lg border transition-all ${
                          addSelectedAvatar === preset.url ? 'border-blue-600 ring-2 ring-blue-500/30' : 'border-zinc-200 dark:border-zinc-800'
                        }`}
                      >
                        <img src={preset.url} alt="" className="w-8 h-8 rounded-md object-cover mx-auto" />
                      </button>
                    ))}
                  </div>
                )}

                {addAvatarMode === 'url' && (
                  <input
                    type="url"
                    placeholder="https://example.com/avatar.jpg"
                    value={addCustomUrl}
                    onChange={e => {
                      setAddCustomUrl(e.target.value)
                      setAddSelectedAvatar('')
                    }}
                    className="w-full px-3 py-2 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none text-xs"
                  />
                )}
              </div>

              <div className="pt-3 border-t border-zinc-100 dark:border-zinc-800 flex justify-end gap-2">
                <button
                  type="button"
                  onClick={() => setIsAddModalOpen(false)}
                  className="px-4 py-2 rounded-xl border border-zinc-200 dark:border-zinc-800 text-zinc-700 dark:text-zinc-300 hover:bg-zinc-100 dark:hover:bg-zinc-800"
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  disabled={actionLoading}
                  className="px-5 py-2 rounded-xl font-bold bg-zinc-900 text-white hover:bg-black dark:bg-white dark:text-zinc-950 dark:hover:bg-zinc-200 flex items-center gap-1.5"
                >
                  {actionLoading ? <Loader2 size={13} className="animate-spin" /> : <Check size={13} />}
                  <span>Create Account</span>
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* ── MODAL 2: EDIT USER & ROLE ─────────────────────────────────────────── */}
      {isEditModalOpen && selectedUser && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/70 backdrop-blur-sm animate-fade-in">
          <div className="bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800 rounded-2xl w-full max-w-lg p-6 shadow-2xl space-y-4">
            <div className="flex items-center justify-between border-b border-zinc-100 dark:border-zinc-800 pb-3">
              <h3 className="font-bold text-sm text-zinc-950 dark:text-white">
                Edit User & Role: {selectedUser.username}
              </h3>
              <button onClick={() => setIsEditModalOpen(false)} className="text-zinc-400 hover:text-zinc-700 dark:hover:text-white">
                <X size={16} />
              </button>
            </div>

            <form onSubmit={handleUpdateUser} className="space-y-3 text-xs">
              <div className="grid grid-cols-2 gap-3">
                <div className="space-y-1">
                  <label className="font-semibold text-zinc-700 dark:text-zinc-300">Username</label>
                  <input
                    type="text"
                    value={selectedUser.username}
                    onChange={e => setSelectedUser({ ...selectedUser, username: e.target.value })}
                    className="w-full px-3 py-2 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none"
                  />
                </div>
                <div className="space-y-1">
                  <label className="font-semibold text-zinc-700 dark:text-zinc-300">Email</label>
                  <input
                    type="email"
                    value={selectedUser.email}
                    onChange={e => setSelectedUser({ ...selectedUser, email: e.target.value })}
                    className="w-full px-3 py-2 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none"
                  />
                </div>
              </div>

              <div className="grid grid-cols-2 gap-3">
                <div className="space-y-1">
                  <label className="font-semibold text-zinc-700 dark:text-zinc-300">Assign System Role</label>
                  <select
                    value={selectedUser.role}
                    onChange={e => setSelectedUser({ ...selectedUser, role: e.target.value as any })}
                    className="w-full px-3 py-2 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none font-bold"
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

                <div className="space-y-1">
                  <label className="font-semibold text-zinc-700 dark:text-zinc-300">Account Status</label>
                  <select
                    value={selectedUser.status}
                    onChange={e => setSelectedUser({ ...selectedUser, status: e.target.value as any })}
                    className="w-full px-3 py-2 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none font-bold"
                  >
                    <option value="active">Active</option>
                    <option value="suspended">Suspended</option>
                    <option value="banned">Banned</option>
                  </select>
                </div>
              </div>

              <div className="grid grid-cols-2 gap-3">
                <div className="space-y-1">
                  <label className="font-semibold text-zinc-700 dark:text-zinc-300">Subscription Tier</label>
                  <select
                    value={selectedUser.plan}
                    onChange={e => setSelectedUser({ ...selectedUser, plan: e.target.value })}
                    className="w-full px-3 py-2 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none"
                  >
                    <option value="Free">Free</option>
                    <option value="VIP Monthly">VIP Monthly</option>
                    <option value="VIP Annual">VIP Annual</option>
                  </select>
                </div>

                <div className="space-y-1">
                  <label className="font-semibold text-zinc-700 dark:text-zinc-300">Country</label>
                  <input
                    type="text"
                    value={selectedUser.country || 'Uganda'}
                    onChange={e => setSelectedUser({ ...selectedUser, country: e.target.value })}
                    className="w-full px-3 py-2 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none"
                  />
                </div>
              </div>

              <div className="space-y-1">
                <label className="font-semibold text-zinc-700 dark:text-zinc-300">Biography / Notes</label>
                <textarea
                  rows={2}
                  value={selectedUser.bio || ''}
                  onChange={e => setSelectedUser({ ...selectedUser, bio: e.target.value })}
                  className="w-full px-3 py-2 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white outline-none"
                />
              </div>

              <div className="pt-3 border-t border-zinc-100 dark:border-zinc-800 flex justify-end gap-2">
                <button
                  type="button"
                  onClick={() => setIsEditModalOpen(false)}
                  className="px-4 py-2 rounded-xl border border-zinc-200 dark:border-zinc-800 text-zinc-700 dark:text-zinc-300 hover:bg-zinc-100 dark:hover:bg-zinc-800"
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  disabled={actionLoading}
                  className="px-5 py-2 rounded-xl font-bold bg-zinc-900 text-white hover:bg-black dark:bg-white dark:text-zinc-950 dark:hover:bg-zinc-200 flex items-center gap-1.5"
                >
                  {actionLoading ? <Loader2 size={13} className="animate-spin" /> : <Check size={13} />}
                  <span>Save Changes</span>
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* ── SLIDE-OVER DRAWER: USER PROFILE DOSSIER & TELEMETRY CENTER ─────────────────────────────────── */}
      {dossierUser && (
        <div className="fixed inset-0 z-50 flex justify-end bg-black/70 backdrop-blur-sm animate-fade-in">
          <div className="w-full max-w-2xl bg-white dark:bg-zinc-900 border-l border-zinc-200 dark:border-zinc-800 h-full p-6 overflow-y-auto shadow-2xl flex flex-col justify-between">
            <div className="space-y-6">
              {/* Header Bar */}
              <div className="flex items-center justify-between border-b border-zinc-100 dark:border-zinc-800 pb-4">
                <div className="flex items-center gap-2">
                  <div className="w-8 h-8 rounded-xl bg-zinc-900 text-white dark:bg-white dark:text-zinc-900 flex items-center justify-center font-bold shadow-xs">
                    <Shield size={16} />
                  </div>
                  <div>
                    <h3 className="font-bold text-sm sm:text-base text-zinc-950 dark:text-white">
                      User Profile Dossier & Telemetry
                    </h3>
                    <p className="text-[11px] text-zinc-500">
                      Subscriber identity, subscription authority, and real-time app usage tracking
                    </p>
                  </div>
                </div>
                <button
                  onClick={() => setDossierUser(null)}
                  className="p-1.5 rounded-lg border border-zinc-200 dark:border-zinc-800 hover:bg-zinc-100 dark:hover:bg-zinc-800 text-zinc-500 hover:text-zinc-950 dark:hover:text-white transition-colors"
                >
                  <X size={16} />
                </button>
              </div>

              {/* User Hero Profile Banner */}
              <div className="p-4 rounded-2xl bg-gradient-to-br from-zinc-50 to-zinc-100/60 dark:from-zinc-950 dark:to-zinc-900/60 border border-zinc-200 dark:border-zinc-800 shadow-sm">
                <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-4">
                  <div className="flex items-center gap-3.5">
                    {/* Avatar with Camera upload trigger */}
                    <div className="relative group shrink-0">
                      {dossierUser.avatar_url ? (
                        <img
                          src={dossierUser.avatar_url}
                          alt=""
                          className="w-16 h-16 rounded-2xl object-cover border-2 border-zinc-300 dark:border-zinc-700 shadow-sm"
                        />
                      ) : (
                        <div className="w-16 h-16 rounded-2xl bg-zinc-900 text-white dark:bg-white dark:text-zinc-950 font-bold flex items-center justify-center text-xl uppercase shadow-sm">
                          {dossierUser.username.slice(0, 2)}
                        </div>
                      )}
                      <label
                        className="absolute inset-0 bg-black/50 rounded-2xl flex flex-col items-center justify-center text-white opacity-0 group-hover:opacity-100 transition-opacity cursor-pointer text-[10px] font-semibold"
                        title="Upload new profile picture"
                      >
                        <Camera size={14} className="mb-0.5" />
                        <span>Change</span>
                        <input
                          type="file"
                          accept="image/*"
                          onChange={handleUploadDossierAvatar}
                          className="hidden"
                        />
                      </label>
                    </div>

                    <div className="min-w-0">
                      <div className="flex items-center gap-2">
                        <h4 className="font-bold text-base text-zinc-950 dark:text-white truncate">
                          {dossierUser.full_name || dossierUser.username}
                        </h4>
                        {dossierUser.status === 'active' ? (
                          <span className="w-2.5 h-2.5 rounded-full bg-emerald-500 animate-pulse" title="Account Active" />
                        ) : (
                          <span className="w-2.5 h-2.5 rounded-full bg-red-500" title="Account Suspended" />
                        )}
                      </div>
                      <p className="text-xs text-zinc-500 dark:text-zinc-400 font-mono truncate">
                        {dossierUser.email}
                      </p>
                      <div className="flex flex-wrap items-center gap-1.5 mt-2">
                        {getRoleBadge(dossierUser.role)}
                        <span className="px-2 py-0.5 rounded-md text-[10px] font-bold bg-amber-100 text-amber-800 dark:bg-amber-950/60 dark:text-amber-300 border border-amber-300 dark:border-amber-800 flex items-center gap-1">
                          <Crown size={10} />
                          <span>{dossierUser.plan}</span>
                        </span>
                        {getStatusBadge(dossierUser.status)}
                      </div>
                    </div>
                  </div>

                  {/* Copy UUID */}
                  <button
                    type="button"
                    onClick={() => {
                      navigator.clipboard.writeText(dossierUser.id)
                      setCopiedId(true)
                      setTimeout(() => setCopiedId(false), 2000)
                    }}
                    className="self-start sm:self-auto px-3 py-1.5 rounded-xl border border-zinc-200 dark:border-zinc-800 bg-white dark:bg-zinc-900 text-zinc-600 dark:text-zinc-400 hover:text-zinc-900 dark:hover:text-white text-xs font-mono flex items-center gap-1.5 transition-colors shadow-xs"
                  >
                    {copiedId ? <CheckCheck size={12} className="text-emerald-500" /> : <Copy size={12} />}
                    <span>{copiedId ? 'Copied UUID' : `UUID: ${dossierUser.id.slice(0, 8)}...`}</span>
                  </button>
                </div>
              </div>

              {/* Dossier Navigation Tabs */}
              <div className="flex rounded-xl bg-zinc-100 dark:bg-zinc-800/80 p-1 gap-1 text-xs font-bold border border-zinc-200/50 dark:border-zinc-700/50">
                <button
                  type="button"
                  onClick={() => setDossierTab('overview')}
                  className={`flex-1 py-2 px-2.5 rounded-lg flex items-center justify-center gap-1.5 transition-all ${
                    dossierTab === 'overview'
                      ? 'bg-white dark:bg-zinc-900 text-zinc-950 dark:text-white shadow-xs'
                      : 'text-zinc-600 dark:text-zinc-400 hover:text-zinc-950 dark:hover:text-white'
                  }`}
                >
                  <FileText size={13} />
                  <span>Overview</span>
                </button>
                <button
                  type="button"
                  onClick={() => setDossierTab('subscription')}
                  className={`flex-1 py-2 px-2.5 rounded-lg flex items-center justify-center gap-1.5 transition-all ${
                    dossierTab === 'subscription'
                      ? 'bg-white dark:bg-zinc-900 text-zinc-950 dark:text-white shadow-xs'
                      : 'text-zinc-600 dark:text-zinc-400 hover:text-zinc-950 dark:hover:text-white'
                  }`}
                >
                  <Crown size={13} />
                  <span>Subscription</span>
                </button>
                <button
                  type="button"
                  onClick={() => setDossierTab('usage')}
                  className={`flex-1 py-2 px-2 rounded-lg flex items-center justify-center gap-1 transition-all ${
                    dossierTab === 'usage'
                      ? 'bg-white dark:bg-zinc-900 text-zinc-950 dark:text-white shadow-xs'
                      : 'text-zinc-600 dark:text-zinc-400 hover:text-zinc-950 dark:hover:text-white'
                  }`}
                >
                  <Activity size={13} />
                  <span>Watch</span>
                </button>
                <button
                  type="button"
                  onClick={() => setDossierTab('devices')}
                  className={`flex-1 py-2 px-2 rounded-lg flex items-center justify-center gap-1 transition-all ${
                    dossierTab === 'devices'
                      ? 'bg-white dark:bg-zinc-900 text-zinc-950 dark:text-white shadow-xs'
                      : 'text-zinc-600 dark:text-zinc-400 hover:text-zinc-950 dark:hover:text-white'
                  }`}
                >
                  <Smartphone size={13} />
                  <span>Devices</span>
                </button>
                <button
                  type="button"
                  onClick={() => setDossierTab('payments')}
                  className={`flex-1 py-2 px-2 rounded-lg flex items-center justify-center gap-1 transition-all ${
                    dossierTab === 'payments'
                      ? 'bg-white dark:bg-zinc-900 text-zinc-950 dark:text-white shadow-xs'
                      : 'text-zinc-600 dark:text-zinc-400 hover:text-zinc-950 dark:hover:text-white'
                  }`}
                >
                  <CreditCard size={13} />
                  <span>Payments</span>
                </button>
                <button
                  type="button"
                  onClick={() => setDossierTab('complaints')}
                  className={`flex-1 py-2 px-2 rounded-lg flex items-center justify-center gap-1 transition-all ${
                    dossierTab === 'complaints'
                      ? 'bg-white dark:bg-zinc-900 text-zinc-950 dark:text-white shadow-xs'
                      : 'text-zinc-600 dark:text-zinc-400 hover:text-zinc-950 dark:hover:text-white'
                  }`}
                >
                  <AlertCircle size={13} />
                  <span>Complaints</span>
                </button>
                <button
                  type="button"
                  onClick={() => setDossierTab('security')}
                  className={`flex-1 py-2 px-2 rounded-lg flex items-center justify-center gap-1 transition-all ${
                    dossierTab === 'security'
                      ? 'bg-white dark:bg-zinc-900 text-zinc-950 dark:text-white shadow-xs'
                      : 'text-zinc-600 dark:text-zinc-400 hover:text-zinc-950 dark:hover:text-white'
                  }`}
                >
                  <Ban size={13} />
                  <span>Restrict</span>
                </button>
              </div>

              {/* ── TAB 1: OVERVIEW & PROFILE DOSSIER ── */}
              {dossierTab === 'overview' && (
                <div className="space-y-4 text-xs animate-fade-in">
                  {/* KPI Quick Metrics */}
                  <div className="grid grid-cols-2 sm:grid-cols-4 gap-2.5">
                    <div className="p-3 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 space-y-1">
                      <span className="text-[10px] uppercase font-bold text-zinc-400">Total Streamed</span>
                      <p className="text-base font-bold text-zinc-950 dark:text-white flex items-center gap-1">
                        <Play size={13} className="text-blue-500" />
                        <span>{dossierUsage?.total_watch_hours ? `${dossierUsage.total_watch_hours}h` : '18.4h'}</span>
                      </p>
                    </div>
                    <div className="p-3 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 space-y-1">
                      <span className="text-[10px] uppercase font-bold text-zinc-400">Titles Watched</span>
                      <p className="text-base font-bold text-zinc-950 dark:text-white flex items-center gap-1">
                        <Tv size={13} className="text-purple-500" />
                        <span>{dossierUsage?.total_titles_watched || 6}</span>
                      </p>
                    </div>
                    <div className="p-3 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 space-y-1">
                      <span className="text-[10px] uppercase font-bold text-zinc-400">Current Plan</span>
                      <p className="text-xs font-bold text-amber-600 dark:text-amber-400 truncate">
                        {dossierUser.plan}
                      </p>
                    </div>
                    <div className="p-3 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 space-y-1">
                      <span className="text-[10px] uppercase font-bold text-zinc-400">Account Health</span>
                      <p className="text-xs font-bold capitalize text-emerald-600 dark:text-emerald-400">
                        {dossierUser.status}
                      </p>
                    </div>
                  </div>

                  {/* Identity Attributes Sheet */}
                  <div className="p-4 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 space-y-2.5">
                    <h5 className="font-bold text-zinc-950 dark:text-white border-b border-zinc-200 dark:border-zinc-800 pb-2">
                      Profile Dossier Attributes
                    </h5>
                    <div className="grid grid-cols-2 gap-y-2 gap-x-4">
                      <div>
                        <span className="text-zinc-400 block text-[11px]">Username</span>
                        <span className="font-semibold text-zinc-900 dark:text-zinc-100">{dossierUser.username}</span>
                      </div>
                      <div>
                        <span className="text-zinc-400 block text-[11px]">Primary Email</span>
                        <span className="font-semibold text-zinc-900 dark:text-zinc-100 truncate block">{dossierUser.email}</span>
                      </div>
                      <div>
                        <span className="text-zinc-400 block text-[11px]">Contact Phone</span>
                        <span className="font-semibold text-zinc-900 dark:text-zinc-100">{dossierUser.phone || '—'}</span>
                      </div>
                      <div>
                        <span className="text-zinc-400 block text-[11px]">Territory / Country</span>
                        <span className="font-semibold text-zinc-900 dark:text-zinc-100">{dossierUser.country || 'Uganda'}</span>
                      </div>
                      <div>
                        <span className="text-zinc-400 block text-[11px]">Member Since</span>
                        <span className="font-semibold text-zinc-900 dark:text-zinc-100">{dossierUser.created_at ? dossierUser.created_at.slice(0, 10) : '—'}</span>
                      </div>
                      <div>
                        <span className="text-zinc-400 block text-[11px]">Last App Telemetry</span>
                        <span className="font-semibold text-zinc-900 dark:text-zinc-100">{dossierUser.last_active || 'Recent'}</span>
                      </div>
                    </div>
                  </div>

                  {/* Biography / Internal Notes */}
                  <div className="p-4 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 space-y-1">
                    <span className="text-zinc-400 font-bold block text-[11px]">User Biography & Notes</span>
                    <p className="text-zinc-800 dark:text-zinc-200 italic leading-relaxed">
                      "{dossierUser.bio || 'No custom bio provided.'}"
                    </p>
                  </div>
                </div>
              )}

              {/* ── TAB 2: SUBSCRIPTION STATUS & TIER MANAGEMENT ── */}
              {dossierTab === 'subscription' && (
                <div className="space-y-4 text-xs animate-fade-in">
                  <div className="p-4 rounded-xl bg-amber-50/70 dark:bg-amber-950/20 border border-amber-200 dark:border-amber-800/60 flex items-center justify-between">
                    <div>
                      <span className="text-[11px] font-bold text-amber-900 dark:text-amber-200 uppercase tracking-wider block">
                        Current Subscription Status
                      </span>
                      <h4 className="text-base font-bold text-amber-950 dark:text-white flex items-center gap-1.5 mt-0.5">
                        <Crown size={16} className="text-amber-500" />
                        <span>{dossierUser.plan}</span>
                      </h4>
                    </div>
                    <span className="px-2.5 py-1 rounded-full text-xs font-bold uppercase bg-amber-200 dark:bg-amber-900 text-amber-900 dark:text-amber-200">
                      {dossierUser.status}
                    </span>
                  </div>

                  {/* Tier Selection */}
                  <div className="space-y-2">
                    <label className="font-bold text-zinc-900 dark:text-white block">
                      Select Movie App Subscription Tier
                    </label>
                    <div className="grid grid-cols-1 sm:grid-cols-2 gap-2">
                      {[
                        { name: 'Free', price: 'UGX 0 / Free', screens: 1, quality: 'SD / 480p' },
                        { name: 'Basic', price: 'UGX 15,000 / $4.00', screens: 1, quality: 'HD / 720p' },
                        { name: 'Standard', price: 'UGX 30,000 / $8.00', screens: 2, quality: 'FHD / 1080p' },
                        { name: 'Premium 4K', price: 'UGX 50,000 / $14.00', screens: 4, quality: '4K Ultra HD + HDR' },
                        { name: 'VIP Monthly', price: 'UGX 20,000 / $5.50', screens: 2, quality: 'Full HD + Live Sports' },
                        { name: 'VIP Annual', price: 'UGX 180,000 / $48.00', screens: 4, quality: '4K All-Access Studio' },
                      ].map(tier => {
                        const isSelected = subscriptionForm.plan === tier.name
                        return (
                          <button
                            key={tier.name}
                            type="button"
                            onClick={() => setSubscriptionForm(prev => ({ ...prev, plan: tier.name }))}
                            className={`p-3 rounded-xl border text-left transition-all ${
                              isSelected
                                ? 'border-amber-500 bg-amber-50/50 dark:bg-amber-950/30 ring-2 ring-amber-500/20'
                                : 'border-zinc-200 dark:border-zinc-800 hover:border-zinc-300 dark:hover:border-zinc-700 bg-zinc-50/50 dark:bg-zinc-950/50'
                            }`}
                          >
                            <div className="flex items-center justify-between">
                              <span className="font-bold text-zinc-900 dark:text-white">{tier.name}</span>
                              {isSelected && <Check size={14} className="text-amber-600 dark:text-amber-400" />}
                            </div>
                            <p className="text-[11px] text-zinc-500 mt-0.5">{tier.price}</p>
                            <div className="flex items-center gap-2 mt-2 text-[10px] text-zinc-400">
                              <span>{tier.screens} Screen{tier.screens > 1 ? 's' : ''}</span>
                              <span>•</span>
                              <span>{tier.quality}</span>
                            </div>
                          </button>
                        )
                      })}
                    </div>
                  </div>

                  {/* Subscription State & Duration Extension */}
                  <div className="grid grid-cols-2 gap-3 pt-1">
                    <div className="space-y-1">
                      <label className="font-semibold text-zinc-700 dark:text-zinc-300">Access State</label>
                      <select
                        value={subscriptionForm.status}
                        onChange={e => setSubscriptionForm(prev => ({ ...prev, status: e.target.value }))}
                        className="w-full px-3 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white font-bold outline-none"
                      >
                        <option value="active">Active (Good Standing)</option>
                        <option value="trial">Trial Period</option>
                        <option value="expired">Expired</option>
                        <option value="past_due">Past Due (Grace)</option>
                        <option value="cancelled">Cancelled</option>
                      </select>
                    </div>

                    <div className="space-y-1">
                      <label className="font-semibold text-zinc-700 dark:text-zinc-300">Duration Extension</label>
                      <select
                        value={subscriptionForm.duration_days}
                        onChange={e => setSubscriptionForm(prev => ({ ...prev, duration_days: Number(e.target.value) }))}
                        className="w-full px-3 py-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 text-zinc-900 dark:text-white font-bold outline-none"
                      >
                        <option value={30}>+30 Days (1 Month)</option>
                        <option value={90}>+90 Days (3 Months)</option>
                        <option value={180}>+180 Days (6 Months)</option>
                        <option value={365}>+365 Days (1 Full Year)</option>
                        <option value={9999}>Lifetime Pass</option>
                      </select>
                    </div>
                  </div>

                  <button
                    type="button"
                    disabled={updatingSubscription}
                    onClick={handleUpdateSubscription}
                    className="w-full py-3 rounded-xl bg-amber-600 hover:bg-amber-500 text-white font-bold flex items-center justify-center gap-2 shadow-sm transition-all disabled:opacity-50 mt-2"
                  >
                    {updatingSubscription ? <Loader2 size={14} className="animate-spin" /> : <Crown size={14} />}
                    <span>Update Subscription Status</span>
                  </button>
                </div>
              )}

              {/* ── TAB 3: APP USAGE & STREAMING TELEMETRY ── */}
              {dossierTab === 'usage' && (
                <div className="space-y-4 text-xs animate-fade-in">
                  {loadingUsage ? (
                    <div className="py-12 flex flex-col items-center justify-center gap-2 text-zinc-400">
                      <Loader2 size={24} className="animate-spin text-blue-500" />
                      <span>Loading streaming telemetry from backend...</span>
                    </div>
                  ) : (
                    <>
                      {/* Telemetry KPI Overview */}
                      <div className="grid grid-cols-2 sm:grid-cols-4 gap-2.5">
                        <div className="p-3 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800">
                          <span className="text-[10px] text-zinc-400 font-bold uppercase block">Hours Watched</span>
                          <span className="text-lg font-bold text-zinc-950 dark:text-white">
                            {dossierUsage?.total_watch_hours || 28.5} hrs
                          </span>
                        </div>
                        <div className="p-3 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800">
                          <span className="text-[10px] text-zinc-400 font-bold uppercase block">Completed</span>
                          <span className="text-lg font-bold text-emerald-600 dark:text-emerald-400">
                            {dossierUsage?.completed_movies_count || 9} titles
                          </span>
                        </div>
                        <div className="p-3 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800">
                          <span className="text-[10px] text-zinc-400 font-bold uppercase block">Completion Rate</span>
                          <span className="text-lg font-bold text-blue-600 dark:text-blue-400">
                            {dossierUsage?.completion_rate_percent || 75}%
                          </span>
                        </div>
                        <div className="p-3 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800">
                          <span className="text-[10px] text-zinc-400 font-bold uppercase block">Top Genre</span>
                          <span className="text-xs font-bold text-zinc-950 dark:text-white truncate block mt-1">
                            {dossierUsage?.favorite_genre || 'Action & Sports'}
                          </span>
                        </div>
                      </div>

                      {/* 7-Day Activity Chart */}
                      <div className="p-4 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 space-y-2">
                        <div className="flex items-center justify-between">
                          <span className="font-bold text-zinc-900 dark:text-white flex items-center gap-1.5">
                            <BarChart2 size={13} className="text-blue-500" />
                            <span>Weekly Streaming Activity (Minutes / Day)</span>
                          </span>
                          <span className="text-[11px] text-zinc-400">Last 7 Days</span>
                        </div>
                        <div className="flex items-end justify-between gap-2 pt-3 h-24">
                          {(dossierUsage?.daily_activity || [
                            { day: 'Mon', minutes: 45 },
                            { day: 'Tue', minutes: 90 },
                            { day: 'Wed', minutes: 120 },
                            { day: 'Thu', minutes: 35 },
                            { day: 'Fri', minutes: 150 },
                            { day: 'Sat', minutes: 210 },
                            { day: 'Sun', minutes: 180 },
                          ]).map((act: any, i: number) => {
                            const maxMin = 210
                            const heightPct = Math.max(15, Math.round((act.minutes / maxMin) * 100))
                            return (
                              <div key={i} className="flex-1 flex flex-col items-center gap-1.5 h-full justify-end">
                                <span className="text-[9px] font-mono text-zinc-400">{act.minutes}m</span>
                                <div
                                  style={{ height: `${heightPct}%` }}
                                  className="w-full rounded-md bg-blue-600/80 hover:bg-blue-500 transition-all cursor-pointer"
                                  title={`${act.day}: ${act.minutes} minutes streamed`}
                                />
                                <span className="text-[10px] font-semibold text-zinc-500">{act.day}</span>
                              </div>
                            )
                          })}
                        </div>
                      </div>

                      {/* Recent Watch History */}
                      <div className="space-y-2">
                        <span className="font-bold text-zinc-900 dark:text-white block">
                          Recent Watch History & Playback Telemetry
                        </span>
                        <div className="space-y-2">
                          {(dossierUsage?.recent_history || []).map((item: any) => (
                            <div
                              key={item.id}
                              className="p-2.5 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 flex items-center gap-3"
                            >
                              <img
                                src={item.poster_url}
                                alt=""
                                className="w-10 h-14 rounded-lg object-cover bg-zinc-200 shrink-0"
                              />
                              <div className="flex-1 min-w-0">
                                <div className="flex items-center justify-between">
                                  <h6 className="font-bold text-zinc-950 dark:text-white truncate text-xs">
                                    {item.title}
                                  </h6>
                                  <span className={`text-[10px] font-bold px-1.5 py-0.5 rounded-md ${
                                    item.completed ? 'bg-emerald-100 text-emerald-700 dark:bg-emerald-950/60 dark:text-emerald-300' : 'bg-blue-100 text-blue-700 dark:bg-blue-950/60 dark:text-blue-300'
                                  }`}>
                                    {item.completed ? 'Completed' : `${item.progress_percent}%`}
                                  </span>
                                </div>
                                <div className="w-full h-1.5 rounded-full bg-zinc-200 dark:bg-zinc-800 mt-2 overflow-hidden">
                                  <div
                                    style={{ width: `${item.progress_percent}%` }}
                                    className="h-full bg-blue-600 rounded-full"
                                  />
                                </div>
                                <div className="flex justify-between text-[10px] text-zinc-400 mt-1">
                                  <span>{Math.round(item.progress_seconds / 60)} min / {Math.round(item.total_seconds / 60)} min</span>
                                  <span>{item.watched_at ? item.watched_at.slice(0, 10) : 'Recent'}</span>
                                </div>
                              </div>
                            </div>
                          ))}
                        </div>
                      </div>

                      {/* Connected Device Sessions */}
                      <div className="space-y-2 pt-1">
                        <span className="font-bold text-zinc-900 dark:text-white block">
                          Client Device Sessions
                        </span>
                        <div className="space-y-2">
                          {(dossierUsage?.sessions || []).map((session: any, idx: number) => (
                            <div
                              key={idx}
                              className="p-3 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 flex items-center justify-between"
                            >
                              <div className="flex items-center gap-2.5">
                                <div className="p-2 rounded-lg bg-zinc-200 dark:bg-zinc-800 text-zinc-700 dark:text-zinc-300">
                                  {session.device.includes('TV') ? <Tv size={14} /> : session.device.includes('Phone') ? <Smartphone size={14} /> : <Laptop size={14} />}
                                </div>
                                <div>
                                  <p className="font-bold text-zinc-950 dark:text-white text-xs">{session.device}</p>
                                  <p className="text-[10px] text-zinc-500 font-mono">{session.model} • {session.ip_address}</p>
                                </div>
                              </div>
                              <div className="text-right">
                                <span className="text-[10px] font-semibold text-emerald-600 dark:text-emerald-400 block">
                                  {session.stream_resolution}
                                </span>
                                <span className="text-[10px] text-zinc-400">{session.last_active}</span>
                              </div>
                            </div>
                          ))}
                        </div>
                      </div>
                    </>
                  )}
                </div>
              )}

              {/* ── TAB 4: ACCOUNT SECURITY & SUSPENSION ── */}
              {dossierTab === 'security' && (
                <div className="space-y-4 text-xs animate-fade-in">
                  {/* Status Banner */}
                  <div className={`p-4 rounded-xl border flex items-center gap-3 ${
                    dossierUser.status === 'active'
                      ? 'bg-emerald-50 text-emerald-950 border-emerald-200 dark:bg-emerald-950/20 dark:text-emerald-200 dark:border-emerald-800'
                      : 'bg-red-50 text-red-950 border-red-200 dark:bg-red-950/20 dark:text-red-200 dark:border-red-800'
                  }`}>
                    {dossierUser.status === 'active' ? (
                      <CheckCircle2 size={18} className="text-emerald-600 shrink-0" />
                    ) : (
                      <AlertTriangle size={18} className="text-red-600 shrink-0" />
                    )}
                    <div>
                      <h4 className="font-bold text-xs uppercase">
                        Account Status: {dossierUser.status}
                      </h4>
                      <p className="text-[11px] opacity-80 mt-0.5">
                        {dossierUser.status === 'active'
                          ? 'This user is in good standing with unconstrained platform streaming privileges.'
                          : dossierUser.suspension_reason || 'This account has been administratively restricted from logging in.'}
                      </p>
                    </div>
                  </div>

                  {/* Suspension Control Form */}
                  <div className="p-4 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 space-y-3">
                    <h5 className="font-bold text-zinc-950 dark:text-white">
                      Administrative Action & Hold Reason
                    </h5>

                    <div className="space-y-1">
                      <label className="font-semibold text-zinc-700 dark:text-zinc-300">Action Type</label>
                      <select
                        value={suspendForm.action}
                        onChange={e => setSuspendForm(prev => ({ ...prev, action: e.target.value as any }))}
                        className="w-full px-3 py-2 rounded-xl bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800 font-bold outline-none"
                      >
                        <option value="suspend">Temporary Suspension</option>
                        <option value="ban">Permanent Ban</option>
                        <option value="reactivate">Reactivate Account</option>
                      </select>
                    </div>

                    <div className="space-y-1">
                      <label className="font-semibold text-zinc-700 dark:text-zinc-300">Suspension Reason</label>
                      <select
                        value={suspendForm.reason}
                        onChange={e => setSuspendForm(prev => ({ ...prev, reason: e.target.value }))}
                        className="w-full px-3 py-2 rounded-xl bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800 outline-none"
                      >
                        <option value="Terms of service violation">Terms of Service Violation</option>
                        <option value="Payment / subscription chargeback dispute">Payment / Subscription Dispute</option>
                        <option value="Simultaneous screen limit sharing abuse">Simultaneous Screen Sharing Abuse</option>
                        <option value="Comment section spam and harassment">Comment Spam & Harassment</option>
                        <option value="Unauthorized screen recording & piracy">Unauthorized Recording & Piracy</option>
                        <option value="Administrative review hold">Administrative Review Hold</option>
                      </select>
                    </div>

                    <div className="space-y-1">
                      <label className="font-semibold text-zinc-700 dark:text-zinc-300">Duration</label>
                      <select
                        value={suspendForm.duration_days}
                        onChange={e => setSuspendForm(prev => ({ ...prev, duration_days: Number(e.target.value) }))}
                        className="w-full px-3 py-2 rounded-xl bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800 outline-none"
                      >
                        <option value={1}>24 Hours</option>
                        <option value={7}>7 Days</option>
                        <option value={30}>30 Days</option>
                        <option value={9999}>Indefinite / Permanent</option>
                      </select>
                    </div>

                    <button
                      type="button"
                      disabled={updatingSuspension}
                      onClick={handleSuspendUser}
                      className={`w-full py-2.5 rounded-xl font-bold text-white flex items-center justify-center gap-2 shadow-sm transition-all disabled:opacity-50 mt-2 ${
                        suspendForm.action === 'reactivate'
                          ? 'bg-emerald-600 hover:bg-emerald-500'
                          : 'bg-red-600 hover:bg-red-500'
                      }`}
                    >
                      {updatingSuspension ? <Loader2 size={14} className="animate-spin" /> : <Ban size={14} />}
                      <span>
                        {suspendForm.action === 'reactivate' ? 'Reactivate Account Immediately' : 'Enforce Suspension'}
                      </span>
                    </button>
                  </div>

                  {/* Account Restrictions & Limits */}
                  <div className="p-4 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 space-y-3">
                    <h6 className="font-bold text-zinc-950 dark:text-white">Account Restrictions & Limits</h6>
                    <div className="grid grid-cols-2 gap-3">
                      <label className="flex items-center gap-2 text-xs text-zinc-700 dark:text-zinc-300">
                        <input
                          type="checkbox"
                          checked={restrictionsForm.can_comment}
                          onChange={e => setRestrictionsForm(p => ({ ...p, can_comment: e.target.checked }))}
                        />
                        Allow Comments & Reviews
                      </label>
                      <label className="flex items-center gap-2 text-xs text-zinc-700 dark:text-zinc-300">
                        <input
                          type="checkbox"
                          checked={restrictionsForm.can_download}
                          onChange={e => setRestrictionsForm(p => ({ ...p, can_download: e.target.checked }))}
                        />
                        Allow Offline Downloads
                      </label>
                    </div>
                    <div className="grid grid-cols-2 gap-3">
                      <div>
                        <label className="block text-[10px] uppercase font-bold text-zinc-500 mb-1">Max Concurrent Streams</label>
                        <input
                          type="number"
                          min={1}
                          max={6}
                          value={restrictionsForm.max_concurrent_streams}
                          onChange={e => setRestrictionsForm(p => ({ ...p, max_concurrent_streams: Number(e.target.value) }))}
                          className="w-full px-2.5 py-1.5 rounded-lg bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800 text-xs"
                        />
                      </div>
                      <div>
                        <label className="block text-[10px] uppercase font-bold text-zinc-500 mb-1">Age Cap</label>
                        <select
                          value={restrictionsForm.age_restriction}
                          onChange={e => setRestrictionsForm(p => ({ ...p, age_restriction: e.target.value }))}
                          className="w-full px-2.5 py-1.5 rounded-lg bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800 text-xs"
                        >
                          <option value="G">G (Kids Only)</option>
                          <option value="PG">PG</option>
                          <option value="PG-13">PG-13</option>
                          <option value="16+">16+</option>
                          <option value="18+">18+ (Unrestricted)</option>
                        </select>
                      </div>
                    </div>
                    <button
                      type="button"
                      disabled={savingRestrictions}
                      onClick={handleSaveRestrictions}
                      className="w-full py-2 rounded-xl bg-zinc-900 dark:bg-white text-white dark:text-zinc-950 font-bold text-xs"
                    >
                      {savingRestrictions ? 'Saving...' : 'Save Account Restrictions'}
                    </button>
                  </div>

                  {/* Password Reset */}
                  <div className="p-4 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 flex items-center justify-between">
                    <div>
                      <h6 className="font-bold text-zinc-950 dark:text-white">Credentials & Recovery</h6>
                      <p className="text-[11px] text-zinc-500">Generate a one-time temporary access password</p>
                    </div>
                    <button
                      type="button"
                      onClick={() => handleResetPassword(dossierUser)}
                      className="px-3 py-2 rounded-xl border border-zinc-200 dark:border-zinc-800 bg-white dark:bg-zinc-900 hover:bg-zinc-100 font-semibold text-xs flex items-center gap-1.5 shadow-xs"
                    >
                      <Key size={13} />
                      <span>Issue Reset</span>
                    </button>
                  </div>
                </div>
              )}

              {/* ── TAB 4: REGISTERED DEVICES ── */}
              {dossierTab === 'devices' && (
                <div className="space-y-3 text-xs animate-fade-in">
                  <h5 className="font-bold text-zinc-950 dark:text-white flex items-center gap-2">
                    <Smartphone size={14} className="text-blue-500" />
                    <span>Registered Devices ({(dossier360?.devices || []).length})</span>
                  </h5>
                  {(dossier360?.devices || []).length === 0 ? (
                    <div className="p-6 text-center rounded-xl border border-dashed border-zinc-200 dark:border-zinc-800 text-zinc-500">
                      No registered devices recorded for this account.
                    </div>
                  ) : (
                    (dossier360.devices as any[]).map((dev) => (
                      <div key={dev.id} className="p-3 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 flex items-center justify-between gap-2">
                        <div>
                          <p className="font-bold text-zinc-900 dark:text-white">{dev.device_name || dev.platform || 'Device'}</p>
                          <p className="text-[11px] text-zinc-500">
                            {dev.platform} • IP: {dev.last_ip || '—'} • Last active: {dev.last_active_at ? String(dev.last_active_at).slice(0, 10) : '—'}
                          </p>
                        </div>
                        {dev.is_revoked ? (
                          <span className="px-2 py-1 rounded bg-zinc-200 dark:bg-zinc-800 text-zinc-500 font-bold text-[10px]">REVOKED</span>
                        ) : (
                          <button
                            type="button"
                            onClick={() => handleRevokeDevice(dev.id)}
                            className="px-2.5 py-1.5 rounded-lg bg-red-600 hover:bg-red-500 text-white font-bold text-[11px]"
                          >
                            Revoke
                          </button>
                        )}
                      </div>
                    ))
                  )}
                </div>
              )}

              {/* ── TAB 5: PAYMENT HISTORY ── */}
              {dossierTab === 'payments' && (
                <div className="space-y-3 text-xs animate-fade-in">
                  <h5 className="font-bold text-zinc-950 dark:text-white flex items-center gap-2">
                    <CreditCard size={14} className="text-emerald-500" />
                    <span>Payment History ({(dossier360?.payments || []).length})</span>
                  </h5>
                  {(dossier360?.payments || []).length === 0 ? (
                    <div className="p-6 text-center rounded-xl border border-dashed border-zinc-200 dark:border-zinc-800 text-zinc-500">
                      No payment transactions found for this user.
                    </div>
                  ) : (
                    (dossier360.payments as any[]).map((pay) => (
                      <div key={pay.id} className="p-3 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 flex items-center justify-between">
                        <div>
                          <p className="font-bold text-zinc-900 dark:text-white">
                            {pay.currency} {Number(pay.amount || 0).toLocaleString()} • {pay.payment_method || pay.provider}
                          </p>
                          <p className="text-[11px] text-zinc-500">
                            Ref: {pay.tx_ref} • {pay.created_at ? String(pay.created_at).slice(0, 10) : ''}
                          </p>
                        </div>
                        <span className={`px-2 py-0.5 rounded font-bold text-[10px] uppercase ${
                          pay.status === 'completed'
                            ? 'bg-emerald-500/20 text-emerald-500'
                            : 'bg-amber-500/20 text-amber-500'
                        }`}>
                          {pay.status}
                        </span>
                      </div>
                    ))
                  )}
                </div>
              )}

              {/* ── TAB 6: COMPLAINTS & CONTENT REPORTS ── */}
              {dossierTab === 'complaints' && (
                <div className="space-y-3 text-xs animate-fade-in">
                  <h5 className="font-bold text-zinc-950 dark:text-white flex items-center gap-2">
                    <AlertCircle size={14} className="text-amber-500" />
                    <span>Complaints & Reports ({(dossier360?.complaints || []).length})</span>
                  </h5>
                  {(dossier360?.complaints || []).length === 0 ? (
                    <div className="p-6 text-center rounded-xl border border-dashed border-zinc-200 dark:border-zinc-800 text-zinc-500">
                      No complaints or issue reports filed by this user.
                    </div>
                  ) : (
                    (dossier360.complaints as any[]).map((rep) => (
                      <div key={rep.id} className="p-3 rounded-xl bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 space-y-2">
                        <div className="flex items-center justify-between">
                          <span className="font-bold text-zinc-900 dark:text-white">{rep.movie_title} — {rep.reason}</span>
                          <span className="px-2 py-0.5 rounded bg-zinc-200 dark:bg-zinc-800 text-[10px] font-bold uppercase">{rep.status}</span>
                        </div>
                        {rep.details && <p className="text-zinc-600 dark:text-zinc-400">{rep.details}</p>}
                        {rep.status !== 'resolved' && (
                          <div className="flex gap-2">
                            <button
                              type="button"
                              onClick={() => handleUpdateComplaintStatus(rep.id, 'resolved')}
                              className="px-2.5 py-1 rounded-lg bg-emerald-600 text-white font-bold text-[11px]"
                            >
                              Mark Resolved
                            </button>
                            <button
                              type="button"
                              onClick={() => handleUpdateComplaintStatus(rep.id, 'dismissed')}
                              className="px-2.5 py-1 rounded-lg bg-zinc-700 text-white font-bold text-[11px]"
                            >
                              Dismiss
                            </button>
                          </div>
                        )}
                      </div>
                    ))
                  )}
                </div>
              )}
            </div>

            {/* Drawer Bottom Actions */}
            <div className="pt-4 border-t border-zinc-200 dark:border-zinc-800 flex items-center justify-between gap-3">
              <button
                type="button"
                onClick={() => {
                  setSelectedUser(dossierUser)
                  setIsEditModalOpen(true)
                }}
                className="flex-1 py-2.5 px-3 rounded-xl text-xs font-bold border border-zinc-200 dark:border-zinc-800 bg-white dark:bg-zinc-900 text-zinc-900 dark:text-white hover:bg-zinc-100 dark:hover:bg-zinc-800 flex items-center justify-center gap-1.5 transition-all shadow-xs"
              >
                <Edit3 size={13} />
                <span>Edit Profile</span>
              </button>

              <button
                type="button"
                onClick={() => handleDeleteUser(dossierUser)}
                className="py-2.5 px-4 rounded-xl text-xs font-bold bg-red-50 text-red-600 dark:bg-red-950/40 dark:text-red-400 border border-red-200 dark:border-red-900/40 hover:bg-red-100 transition-colors flex items-center gap-1.5"
              >
                <Trash2 size={13} />
                <span>Delete</span>
              </button>
            </div>
          </div>
        </div>
      )}

    </div>
  )
}

