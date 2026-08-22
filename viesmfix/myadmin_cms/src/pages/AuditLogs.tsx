import React, { useEffect, useState } from 'react'
import { api, type AuditLog } from '@/lib/api'
import { ClipboardList, RefreshCw, Loader2, ChevronRight, ChevronLeft } from 'lucide-react'

const ACTION_COLOR: Record<string, string> = {
  CREATE_MEDIA_STREAM:  'badge-blue',
  TRIGGER_TRANSCODING:  'badge-amber',
  CREATE_LIVE_SCHEDULE: 'badge-blue',
  UPSERT_PRICING_TIER:  'badge-green',
  ASSIGN_USER_ROLE:     'badge-amber',
  UPDATE_FEATURE_FLAG:  'badge-blue',
  CREATE_MOVIE:         'badge-green',
  UPDATE_MOVIE:         'badge-amber',
  DELETE_MOVIE:         'badge-red',
  UPDATE_USER_STATUS:   'badge-red',
}

export default function AuditLogs() {
  const [logs, setLogs]       = useState<AuditLog[]>([])
  const [loading, setLoading] = useState(true)
  const [page, setPage]       = useState(0)
  const PAGE_SIZE = 20

  const load = async (p: number) => {
    setLoading(true)
    try {
      const r = await api.get('/admin/audit-logs', { params: { limit: PAGE_SIZE, offset: p * PAGE_SIZE } })
      setLogs(Array.isArray(r.data) ? r.data : [])
    } catch { setLogs([]) } finally { setLoading(false) }
  }

  useEffect(() => { load(page) }, [page])

  return (
    <div className="space-y-5 animate-fade-in">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-xl font-bold text-surface-50">Audit Logs</h2>
          <p className="text-sm text-surface-400">Full administrator action trail — immutable record</p>
        </div>
        <button onClick={() => load(page)} className="btn-ghost"><RefreshCw size={14} />Refresh</button>
      </div>

      <div className="glass-card overflow-hidden">
        {loading
          ? <div className="flex items-center justify-center py-16 text-surface-500"><Loader2 size={20} className="animate-spin mr-2" />Loading…</div>
          : (
            <table className="data-table">
              <thead><tr>
                <th>Time</th><th>Admin</th><th>Action</th>
                <th>Table</th><th>Target ID</th><th>IP</th>
              </tr></thead>
              <tbody>
                {logs.length === 0 && (
                  <tr><td colSpan={6} className="text-center py-12 text-surface-500">
                    <ClipboardList size={28} className="mx-auto mb-2 opacity-30" />
                    No audit entries yet. They appear as admins perform actions.
                  </td></tr>
                )}
                {logs.map(l => (
                  <tr key={l.id}>
                    <td className="text-xs font-mono text-surface-400 whitespace-nowrap">
                      {new Date(l.created_at).toLocaleString()}
                    </td>
                    <td className="text-xs font-mono text-surface-400 max-w-[9rem] truncate">{l.admin_id}</td>
                    <td>
                      <span className={ACTION_COLOR[l.action_type] ?? 'badge-blue'}>
                        {l.action_type}
                      </span>
                    </td>
                    <td className="text-xs font-mono text-surface-300">{l.target_table}</td>
                    <td className="text-xs font-mono text-surface-500">{l.target_id}</td>
                    <td className="text-xs font-mono text-surface-500">{l.ip_address}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          )
        }
      </div>

      {/* Pagination */}
      <div className="flex items-center gap-3 text-sm text-surface-400">
        <button onClick={() => setPage(p => Math.max(0, p - 1))} disabled={page === 0} className="btn-ghost py-1 px-2">
          <ChevronLeft size={14} />
        </button>
        <span>Page {page + 1}</span>
        <button onClick={() => setPage(p => p + 1)} disabled={logs.length < PAGE_SIZE} className="btn-ghost py-1 px-2">
          <ChevronRight size={14} />
        </button>
      </div>
    </div>
  )
}
