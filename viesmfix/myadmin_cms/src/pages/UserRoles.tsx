import React, { useEffect, useMemo, useState } from 'react'
import { api } from '@/lib/api'
import {
  Users, Search, Shield, Loader2, RefreshCw, Save, Ban,
  CheckCircle, AlertTriangle, Mail, UserCheck, Edit3
} from 'lucide-react'

const ROLES = ['super_admin', 'content_admin', 'moderator', 'finance_admin', 'support_agent', 'auditor', 'vip_user', 'user']
const ROLE_BADGE: Record<string, string> = {
  super_admin:    'bg-red-500/15 text-red-400 border border-red-500/30',
  content_admin:  'bg-amber-500/15 text-amber-400 border border-amber-500/30',
  moderator:      'bg-blue-500/15 text-blue-400 border border-blue-500/30',
  finance_admin:  'bg-emerald-500/15 text-emerald-400 border border-emerald-500/30',
  support_agent:  'bg-cyan-500/15 text-cyan-400 border border-cyan-500/30',
  auditor:        'bg-purple-500/15 text-purple-400 border border-purple-500/30',
  vip_user:       'bg-yellow-500/15 text-yellow-400 border border-yellow-500/30',
  user:           'bg-zinc-500/15 text-zinc-300 border border-zinc-500/30',
}

interface UserRow {
  id: string
  email: string
  full_name?: string | null
  username?: string
  avatar_url?: string | null
  role: string | null
  created_at: string
  status?: string
  plan?: string
  country?: string
  new_password?: string
  grant_free_access?: boolean
}

function getInitials(name?: string | null, email?: string): string {
  const src = (name || email || 'U').trim()
  const parts = src.split(/\s+/)
  if (parts.length >= 2) return `${parts[0][0]}${parts[1][0]}`.toUpperCase()
  return src.slice(0, 2).toUpperCase()
}

export default function UserRoles() {
  const [users, setUsers]         = useState<UserRow[]>([])
  const [loading, setLoading]     = useState(true)
  const [search, setSearch]       = useState('')
  const [roleFilter, setRoleFilter]     = useState('all')
  const [statusFilter, setStatusFilter] = useState('all')
  const [editing, setEditing]     = useState<{ userId: string; role: string } | null>(null)
  const [saving, setSaving]       = useState(false)
  const [statusAction, setStatusAction] = useState<{ userId: string; status: string } | null>(null)
  const [msg, setMsg]             = useState('')
  const [msgType, setMsgType]     = useState<'success' | 'error'>('success')
  const [showRegister, setShowRegister] = useState(false)
  const [registerForm, setRegisterForm] = useState({ email: '', password: '', full_name: '', role: 'user', grant_free_access: false })
  const [registering, setRegistering]   = useState(false)
  const [editUser, setEditUser]         = useState<UserRow | null>(null)
  const [savingUser, setSavingUser]     = useState(false)

  const showMsg = (text: string, type: 'success' | 'error' = 'success') => {
    setMsg(text)
    setMsgType(type)
    setTimeout(() => setMsg(''), 4000)
  }

  const load = async () => {
    setLoading(true)
    try {
      let list: UserRow[] = []
      try {
        const res = await api.get('/admin/users')
        list = Array.isArray(res.data) ? res.data : (res.data?.users ?? [])
      } catch {
        const res = await api.get('/catalog/users', { params: { search, limit: 100 } })
        list = Array.isArray(res.data) ? res.data : (res.data?.users ?? [])
      }
      setUsers(list)
    } catch {
      setUsers([])
    } finally {
      setLoading(false)
    }
  }

  useEffect(() => { load() }, [])

  const filteredUsers = useMemo(() => {
    const q = search.trim().toLowerCase()
    return users.filter(u => {
      const matchesSearch = !q
        || (u.full_name || '').toLowerCase().includes(q)
        || (u.email || '').toLowerCase().includes(q)
        || (u.username || '').toLowerCase().includes(q)
      const matchesRole = roleFilter === 'all' || (u.role || 'user') === roleFilter
      const matchesStatus = statusFilter === 'all' || (u.status || 'active') === statusFilter
      return matchesSearch && matchesRole && matchesStatus
    })
  }, [users, search, roleFilter, statusFilter])

  const stats = useMemo(() => {
    const total = users.length
    const admins = users.filter(u => ['super_admin', 'content_admin', 'moderator', 'finance_admin', 'support_agent', 'auditor'].includes(u.role || '')).length
    const active = users.filter(u => (u.status || 'active') === 'active').length
    const restricted = users.filter(u => ['suspended', 'banned'].includes(u.status || '')).length
    return { total, admins, active, restricted }
  }, [users])

  const registerAdmin = async (e: React.FormEvent) => {
    e.preventDefault()
    setRegistering(true)
    try {
      const res = await api.post('/admin/register', registerForm)
      showMsg(res.data?.message || 'User registered successfully!')
      setShowRegister(false)
      setRegisterForm({ email: '', password: '', full_name: '', role: 'user', grant_free_access: false })
      load()
    } catch (err: any) {
      showMsg(err.response?.data?.error || 'Failed to register admin', 'error')
    } finally {
      setRegistering(false)
    }
  }

  const saveRole = async () => {
    if (!editing) return
    setSaving(true)
    try {
      await api.post(`/admin/users/${editing.userId}/role`, null, { params: { role: editing.role } })
      showMsg(`Role updated to ${editing.role}`)
      setEditing(null)
      load()
    } catch {
      showMsg('Failed to update role', 'error')
      setEditing(null)
    } finally {
      setSaving(false)
    }
  }

  const updateStatus = async (userId: string, status: string) => {
    setStatusAction({ userId, status })
    try {
      await api.patch(`/admin/users/${userId}/status`, { status, reason: `Admin action: ${status}` })
      showMsg(`User marked as ${status}`)
      setUsers(u => u.map(r => r.id === userId ? { ...r, status } : r))
    } catch {
      showMsg('Failed to update user status', 'error')
    } finally {
      setStatusAction(null)
    }
  }

  const saveUserEdit = async (e: React.FormEvent) => {
    e.preventDefault()
    if (!editUser) return
    setSavingUser(true)
    try {
      await api.patch(`/admin/users/${editUser.id}`, {
        full_name: editUser.full_name ?? '',
        username: editUser.username ?? '',
        email: editUser.email,
        role: editUser.role ?? 'user',
        status: editUser.status ?? 'active',
        plan: editUser.grant_free_access ? (editUser.plan && editUser.plan !== 'Free' ? editUser.plan : 'Complimentary VIP') : (editUser.plan ?? 'Free'),
        country: editUser.country ?? '',
        ...(editUser.new_password ? { new_password: editUser.new_password } : {}),
        ...(editUser.grant_free_access !== undefined ? { grant_free_access: editUser.grant_free_access } : {}),
      })
      showMsg('User details updated successfully')
      setEditUser(null)
      load()
    } catch (err: any) {
      showMsg(err.response?.data?.error || 'Failed to update user details', 'error')
    } finally {
      setSavingUser(false)
    }
  }

  return (
    <div className="space-y-5 animate-fade-in">
      {/* Header */}
      <div className="flex flex-wrap items-center justify-between gap-4">
        <div>
          <h2 className="text-xl font-bold text-surface-50">User Management & RBAC</h2>
          <p className="text-sm text-surface-400">Assign roles, review accounts, suspend, or ban platform users</p>
        </div>
        <div className="flex items-center gap-2.5">
          <button onClick={() => setShowRegister(true)} className="btn-primary">
            <Shield size={14} className="mr-2" /> Register User / Admin
          </button>
          <button onClick={load} className="btn-ghost">
            <RefreshCw size={14} className="mr-1.5" /> Refresh
          </button>
        </div>
      </div>

      {/* KPI Summary */}
      <div className="grid grid-cols-2 sm:grid-cols-4 gap-3">
        <div className="p-3.5 rounded-xl bg-surface-900/70 border border-surface-800">
          <div className="text-xs text-surface-400">Total Users</div>
          <div className="text-2xl font-bold text-white mt-0.5">{stats.total}</div>
        </div>
        <div className="p-3.5 rounded-xl bg-surface-900/70 border border-surface-800">
          <div className="text-xs text-surface-400">Staff & Admins</div>
          <div className="text-2xl font-bold text-red-400 mt-0.5">{stats.admins}</div>
        </div>
        <div className="p-3.5 rounded-xl bg-surface-900/70 border border-surface-800">
          <div className="text-xs text-surface-400">Active Accounts</div>
          <div className="text-2xl font-bold text-emerald-400 mt-0.5">{stats.active}</div>
        </div>
        <div className="p-3.5 rounded-xl bg-surface-900/70 border border-surface-800">
          <div className="text-xs text-surface-400">Suspended / Banned</div>
          <div className="text-2xl font-bold text-amber-400 mt-0.5">{stats.restricted}</div>
        </div>
      </div>

      {/* Edit User Modal */}
      {editUser && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/65 backdrop-blur-sm p-4 animate-fade-in">
          <div className="bg-surface-900 border border-surface-700 rounded-2xl p-6 w-full max-w-lg shadow-2xl">
            <h3 className="text-lg font-bold text-white mb-1">Edit User Account</h3>
            <p className="text-xs text-surface-400 mb-4">Super Admin: Update profile, email, role, plan, or status.</p>
            <form onSubmit={saveUserEdit} className="space-y-3">
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                <div>
                  <label className="block text-xs text-surface-400 mb-1">Full Name</label>
                  <input className="input-field w-full" value={editUser.full_name ?? ''} onChange={e => setEditUser({ ...editUser, full_name: e.target.value })} />
                </div>
                <div>
                  <label className="block text-xs text-surface-400 mb-1">Username</label>
                  <input className="input-field w-full" value={editUser.username ?? ''} onChange={e => setEditUser({ ...editUser, username: e.target.value })} />
                </div>
              </div>
              <div>
                <label className="block text-xs text-surface-400 mb-1">Email</label>
                <input required type="email" className="input-field w-full" value={editUser.email ?? ''} onChange={e => setEditUser({ ...editUser, email: e.target.value })} />
              </div>
              <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
                <div>
                  <label className="block text-xs text-surface-400 mb-1">Role</label>
                  <select className="input-field w-full" value={editUser.role ?? 'user'} onChange={e => setEditUser({ ...editUser, role: e.target.value })}>
                    {ROLES.map(r => <option key={r} value={r}>{r}</option>)}
                  </select>
                </div>
                <div>
                  <label className="block text-xs text-surface-400 mb-1">Status</label>
                  <select className="input-field w-full" value={editUser.status ?? 'active'} onChange={e => setEditUser({ ...editUser, status: e.target.value })}>
                    <option value="active">active</option>
                    <option value="suspended">suspended</option>
                    <option value="banned">banned</option>
                  </select>
                </div>
                <div>
                  <label className="block text-xs text-surface-400 mb-1">Plan</label>
                  <input className="input-field w-full" value={editUser.plan ?? 'Free'} onChange={e => setEditUser({ ...editUser, plan: e.target.value })} />
                </div>
              </div>
              <div>
                <label className="block text-xs text-surface-400 mb-1">Country</label>
                <input className="input-field w-full" value={editUser.country ?? ''} onChange={e => setEditUser({ ...editUser, country: e.target.value })} />
              </div>
              <div>
                <label className="block text-xs text-surface-400 mb-1">New Password (optional)</label>
                <input
                  type="password"
                  minLength={6}
                  placeholder="Leave blank to keep current password"
                  className="input-field w-full"
                  value={editUser.new_password ?? ''}
                  onChange={e => setEditUser({ ...editUser, new_password: e.target.value })}
                />
              </div>
              <label className="flex items-center gap-2.5 p-3 rounded-xl bg-emerald-500/10 border border-emerald-500/25 text-xs text-emerald-300 cursor-pointer">
                <input
                  type="checkbox"
                  checked={Boolean(editUser.grant_free_access || (editUser.plan && editUser.plan !== 'Free'))}
                  onChange={e => setEditUser({
                    ...editUser,
                    grant_free_access: e.target.checked,
                    plan: e.target.checked ? 'Complimentary VIP' : 'Free',
                  })}
                />
                <span>Grant complimentary free access to all subscription content</span>
              </label>
              <div className="flex items-center gap-3 pt-4 border-t border-surface-800">
                <button type="submit" disabled={savingUser} className="btn-primary flex-1 justify-center">
                  {savingUser ? <Loader2 size={16} className="animate-spin" /> : 'Save Changes'}
                </button>
                <button type="button" onClick={() => setEditUser(null)} className="btn-ghost flex-1 justify-center">Cancel</button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* Register Modal */}
      {showRegister && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/65 backdrop-blur-sm p-4 animate-fade-in">
          <div className="bg-surface-900 border border-surface-700 rounded-2xl p-6 w-full max-w-md shadow-2xl">
            <h3 className="text-lg font-bold text-white mb-1">Register Mobile User or Admin</h3>
            <p className="text-xs text-surface-400 mb-4">Creates a new mobile app user or admin account (or updates an existing email).</p>
            <form onSubmit={registerAdmin} className="space-y-3.5">
              <div>
                <label className="block text-xs text-surface-400 mb-1">Full Name</label>
                <input required className="input-field w-full" placeholder="John Doe" value={registerForm.full_name} onChange={e => setRegisterForm({ ...registerForm, full_name: e.target.value })} />
              </div>
              <div>
                <label className="block text-xs text-surface-400 mb-1">Email</label>
                <input required type="email" className="input-field w-full" placeholder="user@example.com" value={registerForm.email} onChange={e => setRegisterForm({ ...registerForm, email: e.target.value })} />
              </div>
              <div>
                <label className="block text-xs text-surface-400 mb-1">Password</label>
                <input required type="password" minLength={6} className="input-field w-full" placeholder="Secure password" value={registerForm.password} onChange={e => setRegisterForm({ ...registerForm, password: e.target.value })} />
              </div>
              <div>
                <label className="block text-xs text-surface-400 mb-1">Account Type / Role</label>
                <select className="input-field w-full" value={registerForm.role} onChange={e => setRegisterForm({ ...registerForm, role: e.target.value })}>
                  <option value="user">Mobile App User (user)</option>
                  <option value="vip_user">Mobile VIP User (vip_user)</option>
                  {ROLES.filter(r => r !== 'user' && r !== 'vip_user').map(r => <option key={r} value={r}>{r}</option>)}
                </select>
              </div>
              <label className="flex items-center gap-2.5 p-3 rounded-xl bg-emerald-500/10 border border-emerald-500/25 text-xs text-emerald-300 cursor-pointer">
                <input
                  type="checkbox"
                  checked={registerForm.grant_free_access}
                  onChange={e => setRegisterForm({ ...registerForm, grant_free_access: e.target.checked })}
                />
                <span>Grant complimentary free access to all subscription content</span>
              </label>
              <div className="flex items-center gap-3 pt-4 border-t border-surface-800">
                <button type="submit" disabled={registering} className="btn-primary flex-1 justify-center">
                  {registering ? <Loader2 size={16} className="animate-spin" /> : 'Register Account'}
                </button>
                <button type="button" onClick={() => setShowRegister(false)} className="btn-ghost flex-1 justify-center">Cancel</button>
              </div>
            </form>
          </div>
        </div>
      )}

      {msg && (
        <div className={`px-4 py-3 rounded-xl text-sm ${msgType === 'success' ? 'bg-emerald-500/10 border border-emerald-500/25 text-emerald-400' : 'bg-red-500/10 border border-red-500/25 text-red-400'}`}>
          {msgType === 'success' ? '✓' : '✗'} {msg}
        </div>
      )}

      {/* Search & Filters */}
      <div className="flex flex-wrap items-center gap-3">
        <div className="relative flex-1 min-w-[220px]">
          <Search size={14} className="absolute left-3 top-1/2 -translate-y-1/2 text-surface-500" />
          <input
            className="input-field pl-9 w-full"
            placeholder="Search by name, email, or username…"
            value={search}
            onChange={e => setSearch(e.target.value)}
          />
        </div>
        <select className="input-field text-xs" value={roleFilter} onChange={e => setRoleFilter(e.target.value)}>
          <option value="all">All Roles</option>
          {ROLES.map(r => <option key={r} value={r}>{r}</option>)}
        </select>
        <select className="input-field text-xs" value={statusFilter} onChange={e => setStatusFilter(e.target.value)}>
          <option value="all">All Statuses</option>
          <option value="active">Active</option>
          <option value="suspended">Suspended</option>
          <option value="banned">Banned</option>
        </select>
      </div>

      {/* Users Table */}
      <div className="glass-card overflow-x-auto">
        {loading ? (
          <div className="flex items-center justify-center py-16 text-surface-500">
            <Loader2 size={20} className="animate-spin mr-2" /> Loading users…
          </div>
        ) : (
          <table className="data-table">
            <thead>
              <tr>
                <th>User</th>
                <th>Email & Plan</th>
                <th>Role</th>
                <th>Status</th>
                <th>Joined</th>
                <th className="text-right">Actions</th>
              </tr>
            </thead>
            <tbody>
              {filteredUsers.length === 0 && (
                <tr>
                  <td colSpan={6} className="text-center py-12 text-surface-500">
                    <Users size={28} className="mx-auto mb-2 opacity-30" />
                    No users match your filters.
                  </td>
                </tr>
              )}
              {filteredUsers.map(u => {
                const status = u.status ?? 'active'
                const displayName = u.full_name || u.username || 'Unnamed User'
                return (
                  <tr key={u.id}>
                    <td>
                      <div className="flex items-center gap-3">
                        {u.avatar_url ? (
                          <img src={u.avatar_url} alt={displayName} className="w-9 h-9 rounded-full object-cover border border-surface-700 shrink-0" />
                        ) : (
                          <div className="w-9 h-9 rounded-full bg-blue-600/20 border border-blue-500/30 text-blue-300 flex items-center justify-center text-xs font-bold shrink-0">
                            {getInitials(u.full_name, u.email)}
                          </div>
                        )}
                        <div className="min-w-0">
                          <div className="font-semibold text-surface-100 truncate">{displayName}</div>
                          {u.username && <div className="text-[11px] text-surface-400 truncate">@{u.username}</div>}
                        </div>
                      </div>
                    </td>
                    <td>
                      <div className="flex items-center gap-1.5 text-sm text-surface-200">
                        <Mail size={12} className="text-surface-400 shrink-0" />
                        <span className="truncate">{u.email || '—'}</span>
                      </div>
                      <div className="text-[11px] text-surface-400 mt-0.5">
                        {u.plan || 'Free'}{u.country ? ` • ${u.country}` : ''}
                      </div>
                    </td>
                    <td>
                      {editing?.userId === u.id ? (
                        <select
                          className="input-field text-xs py-1"
                          value={editing.role}
                          onChange={e => setEditing({ userId: u.id, role: e.target.value })}
                        >
                          {ROLES.map(r => <option key={r} value={r}>{r}</option>)}
                        </select>
                      ) : (
                        <span className={`inline-block px-2.5 py-0.5 rounded-full text-[11px] font-semibold ${ROLE_BADGE[u.role ?? 'user'] ?? ROLE_BADGE.user}`}>
                          {u.role ?? 'user'}
                        </span>
                      )}
                    </td>
                    <td>
                      <span className={`inline-flex items-center gap-1 px-2 py-0.5 rounded-full text-[11px] font-semibold ${
                        status === 'active'
                          ? 'bg-emerald-500/15 text-emerald-400'
                          : status === 'suspended'
                            ? 'bg-amber-500/15 text-amber-400'
                            : 'bg-red-500/15 text-red-400'
                      }`}>
                        <UserCheck size={11} /> {status}
                      </span>
                    </td>
                    <td className="text-xs font-mono text-surface-400">
                      {u.created_at ? new Date(u.created_at).toLocaleDateString() : '—'}
                    </td>
                    <td>
                      <div className="flex items-center justify-end gap-1.5">
                        {editing?.userId === u.id ? (
                          <>
                            <button onClick={saveRole} disabled={saving} className="btn-primary text-xs py-1 px-2.5">
                              {saving ? <Loader2 size={12} className="animate-spin" /> : <Save size={12} className="mr-1" />} Save
                            </button>
                            <button onClick={() => setEditing(null)} className="btn-ghost text-xs py-1 px-2">Cancel</button>
                          </>
                        ) : (
                          <>
                            <button
                              onClick={() => setEditUser({ ...u })}
                              className="btn-ghost text-xs py-1 px-2.5 border border-surface-700"
                              title="Edit user details"
                            >
                              <Edit3 size={12} className="mr-1" /> Edit
                            </button>
                            <button
                              onClick={() => setEditing({ userId: u.id, role: u.role ?? 'user' })}
                              className="btn-ghost text-xs py-1 px-2.5 border border-surface-700"
                            >
                              <Shield size={12} className="mr-1" /> Role
                            </button>
                          </>
                        )}
                        {status === 'active' ? (
                          <>
                            <button
                              onClick={() => updateStatus(u.id, 'suspended')}
                              disabled={statusAction?.userId === u.id}
                              className="px-2.5 py-1 rounded-lg text-xs font-medium bg-amber-500/10 text-amber-400 hover:bg-amber-500/20 inline-flex items-center gap-1"
                              title="Suspend user"
                            >
                              <AlertTriangle size={12} /> Suspend
                            </button>
                            <button
                              onClick={() => updateStatus(u.id, 'banned')}
                              disabled={statusAction?.userId === u.id}
                              className="px-2.5 py-1 rounded-lg text-xs font-medium bg-red-500/10 text-red-400 hover:bg-red-500/20 inline-flex items-center gap-1"
                              title="Ban user"
                            >
                              <Ban size={12} /> Ban
                            </button>
                          </>
                        ) : (
                          <button
                            onClick={() => updateStatus(u.id, 'active')}
                            disabled={statusAction?.userId === u.id}
                            className="px-2.5 py-1 rounded-lg text-xs font-medium bg-emerald-500/10 text-emerald-400 hover:bg-emerald-500/20 inline-flex items-center gap-1"
                            title="Reactivate user"
                          >
                            <CheckCircle size={12} /> Activate
                          </button>
                        )}
                      </div>
                    </td>
                  </tr>
                )
              })}
            </tbody>
          </table>
        )}
      </div>
    </div>
  )
}
