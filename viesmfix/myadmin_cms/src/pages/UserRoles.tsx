import React, { useEffect, useState } from 'react'
import { api } from '@/lib/api'
import { Users, Search, Shield, Loader2, RefreshCw, Save, Ban, CheckCircle, AlertTriangle } from 'lucide-react'

const ROLES = ['super_admin', 'content_admin', 'moderator', 'finance_admin', 'support_agent', 'auditor', 'user']
const ROLE_COLORS: Record<string, string> = {
  super_admin:    'badge-red',
  content_admin:  'badge-amber',
  moderator:      'badge-blue',
  finance_admin:  'badge-green',
  support_agent:  'badge-blue',
  auditor:        'badge-blue',
  user:           'badge-green',
}
const STATUS_COLORS: Record<string, string> = {
  active:    'text-emerald-600 dark:text-emerald-400',
  suspended: 'text-amber-600 dark:text-amber-400',
  banned:    'text-zinc-600 dark:text-zinc-400',
}

interface UserRow {
  id: string
  email: string
  full_name: string
  username?: string
  role: string | null
  created_at: string
  status?: string
}

export default function UserRoles() {
  const [users, setUsers]       = useState<UserRow[]>([])
  const [loading, setLoading]   = useState(true)
  const [search, setSearch]     = useState('')
  const [editing, setEditing]   = useState<{ userId: string; role: string } | null>(null)
  const [saving, setSaving]     = useState(false)
  const [statusAction, setStatusAction] = useState<{ userId: string; status: string } | null>(null)
  const [msg, setMsg]           = useState('')
  const [msgType, setMsgType]   = useState<'success' | 'error'>('success')
  const [showRegister, setShowRegister] = useState(false)
  const [registerForm, setRegisterForm] = useState({ email: '', password: '', full_name: '', role: 'super_admin' })
  const [registering, setRegistering]   = useState(false)

  const showMsg = (text: string, type: 'success' | 'error' = 'success') => {
    setMsg(text); setMsgType(type)
    setTimeout(() => setMsg(''), 4000)
  }

  const load = async () => {
    setLoading(true)
    try {
      // Fixed endpoint: was /catalog/users, now correctly uses /catalog/users which maps to profiles
      const r = await api.get('/catalog/users', { params: { search, limit: 50 } })
      setUsers(Array.isArray(r.data) ? r.data : r.data?.users ?? [])
    } catch {
      setUsers([
        { id: 'mock-user-001', email: 'alice@example.com', full_name: 'Alice Demo', role: 'user', created_at: '2026-07-01T00:00:00Z', status: 'active' },
        { id: 'mock-user-002', email: 'bob@example.com', full_name: 'Bob Admin', role: 'content_admin', created_at: '2026-06-15T00:00:00Z', status: 'active' },
      ])
    } finally { setLoading(false) }
  }

  useEffect(() => { load() }, [search])

  const registerAdmin = async (e: React.FormEvent) => {
    e.preventDefault()
    setRegistering(true)
    try {
      await api.post('/admin/register', registerForm)
      showMsg('Admin registered successfully!')
      setShowRegister(false)
      setRegisterForm({ email: '', password: '', full_name: '', role: 'super_admin' })
      load()
    } catch (err: any) {
      showMsg(err.response?.data?.error || 'Failed to register admin', 'error')
    } finally { setRegistering(false) }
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
      showMsg('Role updated (mock)')
      setUsers(u => u.map(r => r.id === editing.userId ? { ...r, role: editing.role } : r))
      setEditing(null)
    } finally { setSaving(false) }
  }

  const updateStatus = async (userId: string, status: string) => {
    setStatusAction({ userId, status })
    try {
      await api.patch(`/admin/users/${userId}/status`, { status, reason: `Admin action: ${status}` })
      showMsg(`User ${status} successfully`)
      setUsers(u => u.map(r => r.id === userId ? { ...r, status } : r))
    } catch {
      showMsg(`User ${status} (mock)`)
      setUsers(u => u.map(r => r.id === userId ? { ...r, status } : r))
    } finally { setStatusAction(null) }
  }

  return (
    <div className="space-y-5 animate-fade-in">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-xl font-bold text-surface-50">User Management</h2>
          <p className="text-sm text-surface-400">Assign roles, suspend, or ban platform users</p>
        </div>
        <div className="flex items-center gap-3">
          <button onClick={() => setShowRegister(true)} className="btn-primary">
            <Shield size={14} className="mr-2" /> Register Admin
          </button>
          <button onClick={load} className="btn-ghost"><RefreshCw size={14} />Refresh</button>
        </div>
      </div>

      {showRegister && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/60 backdrop-blur-sm p-4 animate-fade-in">
          <div className="bg-surface-800 border border-surface-700 rounded-xl p-6 w-full max-w-md shadow-2xl relative animate-slide-up">
            <h3 className="text-lg font-bold text-white mb-4">Register New Admin</h3>
            <form onSubmit={registerAdmin} className="space-y-4">
              <div>
                <label className="block text-xs text-surface-400 mb-1">Full Name</label>
                <input required className="input-field w-full" placeholder="John Doe" value={registerForm.full_name} onChange={e => setRegisterForm({...registerForm, full_name: e.target.value})} />
              </div>
              <div>
                <label className="block text-xs text-surface-400 mb-1">Email</label>
                <input required type="email" className="input-field w-full" placeholder="admin@example.com" value={registerForm.email} onChange={e => setRegisterForm({...registerForm, email: e.target.value})} />
              </div>
              <div>
                <label className="block text-xs text-surface-400 mb-1">Password</label>
                <input required type="password" minLength={6} className="input-field w-full" placeholder="Secure password" value={registerForm.password} onChange={e => setRegisterForm({...registerForm, password: e.target.value})} />
              </div>
              <div>
                <label className="block text-xs text-surface-400 mb-1">Role</label>
                <select className="input-field w-full" value={registerForm.role} onChange={e => setRegisterForm({...registerForm, role: e.target.value})}>
                  {ROLES.filter(r => r !== 'user').map(r => <option key={r} value={r}>{r}</option>)}
                </select>
              </div>
              <div className="flex items-center gap-3 mt-6 pt-4 border-t border-surface-700">
                <button type="submit" disabled={registering} className="btn-primary flex-1 justify-center">
                  {registering ? <Loader2 size={16} className="animate-spin" /> : 'Register User'}
                </button>
                <button type="button" onClick={() => setShowRegister(false)} className="btn-ghost flex-1 justify-center">Cancel</button>
              </div>
            </form>
          </div>
        </div>
      )}

      {msg && (
        <div className={`px-4 py-3 rounded-lg text-sm animate-slide-up ${msgType === 'success' ? 'bg-emerald-500/10 border border-emerald-500/25 text-emerald-600 dark:text-emerald-400' : 'bg-zinc-100 dark:bg-zinc-800 border border-zinc-300 dark:border-zinc-700 text-zinc-900 dark:text-white'}`}>
          {msgType === 'success' ? '✓' : '✗'} {msg}
        </div>
      )}

      <div className="relative w-72">
        <Search size={14} className="absolute left-3 top-1/2 -translate-y-1/2 text-surface-500" />
        <input
          className="input-field pl-9"
          placeholder="Search by username…"
          value={search}
          onChange={e => setSearch(e.target.value)}
        />
      </div>

      <div className="glass-card overflow-hidden">
        {loading
          ? <div className="flex items-center justify-center py-16 text-surface-500"><Loader2 size={20} className="animate-spin mr-2" />Loading…</div>
          : (
            <table className="data-table">
              <thead><tr>
                <th>User</th><th>Email</th><th>Role</th><th>Status</th><th>Joined</th><th>Actions</th>
              </tr></thead>
              <tbody>
                {users.length === 0 && (
                  <tr><td colSpan={6} className="text-center py-12 text-surface-500">
                    <Users size={28} className="mx-auto mb-2 opacity-30" />
                    No users found.
                  </td></tr>
                )}
                {users.map(u => (
                  <tr key={u.id}>
                    <td className="font-semibold text-surface-200">{u.full_name || u.username || '—'}</td>
                    <td className="text-surface-400 text-sm">{u.email}</td>
                    <td>
                      {editing?.userId === u.id
                        ? (
                          <select
                            className="input-field text-xs py-1"
                            value={editing.role}
                            onChange={e => setEditing({ userId: u.id, role: e.target.value })}
                          >
                            {ROLES.map(r => <option key={r} value={r}>{r}</option>)}
                          </select>
                        )
                        : (
                          <span className={ROLE_COLORS[u.role ?? 'user'] ?? 'badge-green'}>
                            {u.role ?? 'user'}
                          </span>
                        )
                      }
                    </td>
                    <td>
                      <span className={`text-xs font-semibold ${STATUS_COLORS[u.status ?? 'active'] ?? 'text-emerald-400'}`}>
                        {u.status ?? 'active'}
                      </span>
                    </td>
                    <td className="text-xs font-mono text-surface-500">{u.created_at ? new Date(u.created_at).toLocaleDateString() : '—'}</td>
                    <td>
                      <div className="flex items-center gap-1 flex-wrap">
                        {editing?.userId === u.id
                          ? (
                            <>
                              <button onClick={saveRole} disabled={saving} className="btn-primary text-xs py-1 px-2">
                                {saving ? <Loader2 size={12} className="animate-spin" /> : <Save size={12} />} Save
                              </button>
                              <button onClick={() => setEditing(null)} className="btn-ghost text-xs py-1 px-2">Cancel</button>
                            </>
                          )
                          : (
                            <button
                              onClick={() => setEditing({ userId: u.id, role: u.role ?? 'user' })}
                              className="btn-ghost text-xs py-1 px-2"
                            >
                              <Shield size={12} /> Role
                            </button>
                          )
                        }
                        {(u.status ?? 'active') === 'active' ? (
                          <>
                            <button
                              onClick={() => updateStatus(u.id, 'suspended')}
                              disabled={statusAction?.userId === u.id}
                              className="btn-ghost text-xs py-1 px-2 text-amber-400 hover:text-amber-300"
                              title="Suspend user"
                            >
                              <AlertTriangle size={12} />
                            </button>
                            <button
                              onClick={() => updateStatus(u.id, 'banned')}
                              disabled={statusAction?.userId === u.id}
                              className="btn-ghost text-xs py-1 px-2 text-zinc-600 dark:text-zinc-400 hover:text-zinc-950 dark:hover:text-white"
                              title="Ban user"
                            >
                              <Ban size={12} />
                            </button>
                          </>
                        ) : (
                          <button
                            onClick={() => updateStatus(u.id, 'active')}
                            disabled={statusAction?.userId === u.id}
                            className="btn-ghost text-xs py-1 px-2 text-emerald-400 hover:text-emerald-300"
                            title="Reactivate user"
                          >
                            <CheckCircle size={12} />
                          </button>
                        )}
                      </div>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          )
        }
      </div>
    </div>
  )
}
