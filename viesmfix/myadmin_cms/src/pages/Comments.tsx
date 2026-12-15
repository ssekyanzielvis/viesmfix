import { useCallback, useEffect, useMemo, useState } from 'react'
import {
  MessageSquare,
  Check,
  Trash2,
  EyeOff,
  AlertTriangle,
  RefreshCw,
  History,
  Clock,
  Pin,
  Plus,
  Search,
  User,
  Film,
  X,
} from 'lucide-react'
import { api } from '../lib/api'

interface CommentRow {
  id: number
  movie_id: number
  movie_title: string | null
  user_id?: string | null
  username?: string | null
  user_email?: string | null
  content: string
  status: 'visible' | 'hidden' | 'deleted' | 'pending'
  is_flagged: boolean
  is_pinned?: boolean
  ai_flag_reason: string | null
  created_at: string
}

interface ModLogRow {
  id: number
  comment_id: number
  admin_id: string | null
  previous_status: string | null
  new_status: string
  created_at: string
  movie_id: number | null
  movie_title: string | null
}

interface CommunityReportRow {
  id: string
  target_type: string
  target_id: string
  target_user_id: string | null
  category: string
  details: string
  auto_flagged: boolean
  status: string
  resolution_notes: string | null
  created_at: string
  reporter_name: string
}

const FILTERS = ['all', 'pending', 'visible', 'hidden', 'deleted'] as const
const LABEL: Record<string, string> = {
  pending: 'Pending',
  visible: 'Published',
  hidden: 'Hidden',
  deleted: 'Removed',
}

const STATUS_BADGE: Record<string, string> = {
  visible: 'bg-emerald-500/15 text-emerald-400 border border-emerald-500/30',
  pending: 'bg-amber-500/15 text-amber-400 border border-amber-500/30',
  hidden: 'bg-zinc-500/20 text-zinc-300 border border-zinc-500/30',
  deleted: 'bg-red-500/15 text-red-400 border border-red-500/30',
}

export default function Comments() {
  const [items, setItems] = useState<CommentRow[]>([])
  const [history, setHistory] = useState<ModLogRow[]>([])
  const [communityReports, setCommunityReports] = useState<CommunityReportRow[]>([])
  const [resolvingReportId, setResolvingReportId] = useState<string | null>(null)
  const [filter, setFilter] = useState<(typeof FILTERS)[number]>('all')
  const [search, setSearch] = useState('')
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState('')
  const [needsSync, setNeedsSync] = useState(false)
  const [showPostModal, setShowPostModal] = useState(false)
  const [posting, setPosting] = useState(false)
  const [formMovieId, setFormMovieId] = useState('')
  const [formMovieTitle, setFormMovieTitle] = useState('')
  const [formContent, setFormContent] = useState('')
  const [formPinned, setFormPinned] = useState(true)

  const load = useCallback(async (silent = false) => {
    if (!silent) setLoading(true)
    setError('')
    try {
      let [cRes, hRes, commRes] = await Promise.all([
        api.get<{ available: boolean; items: CommentRow[] }>('/admin/analytics/comments', {
          params: { limit: 150 },
        }),
        api.get<{ available: boolean; items: ModLogRow[] }>('/admin/analytics/comments/moderation-log'),
        api.get<{ available: boolean; items: CommunityReportRow[] }>('/community/admin/moderation-queue', {
          params: { status_filter: 'open', limit: 100 },
        }).catch(() => ({ data: { available: false, items: [] } })),
      ])
      if (!cRes.data.available) {
        await new Promise(resolve => setTimeout(resolve, 600))
        cRes = await api.get<{ available: boolean; items: CommentRow[] }>('/admin/analytics/comments', {
          params: { limit: 150 },
        })
      }
      setItems(cRes.data.items ?? [])
      setHistory(hRes.data.items ?? [])
      setCommunityReports(commRes.data.items ?? [])
      setNeedsSync(!cRes.data.available)
    } catch {
      setNeedsSync(true)
    } finally {
      if (!silent) setLoading(false)
    }
  }, [])

  useEffect(() => {
    load()
  }, [load])

  useEffect(() => {
    if (!needsSync) return
    const timer = window.setTimeout(() => {
      load(true)
    }, 3000)
    return () => window.clearTimeout(timer)
  }, [needsSync, load])

  const kpis = useMemo(() => {
    const published = items.filter(c => c.status === 'visible').length
    const pending = items.filter(c => c.status === 'pending').length
    const flagged = items.filter(c => c.is_flagged).length
    const moderatedOut = items.filter(c => c.status === 'hidden' || c.status === 'deleted').length
    return {
      total: items.length,
      published,
      pending,
      flagged,
      moderatedOut,
    }
  }, [items])

  const countByStatus = useMemo(() => {
    const counts: Record<string, number> = {
      all: items.length,
      pending: 0,
      visible: 0,
      hidden: 0,
      deleted: 0,
    }
    for (const c of items) {
      counts[c.status] = (counts[c.status] ?? 0) + 1
    }
    return counts
  }, [items])

  const moderate = async (id: number, status: 'visible' | 'pending' | 'hidden' | 'deleted') => {
    if (status === 'deleted' && !window.confirm('Remove this comment? It will be hidden from all users.')) {
      return
    }
    try {
      await api.patch(`/admin/analytics/comments/${id}/status`, { status })
      load()
    } catch {
      setError('Moderation action failed.')
    }
  }

  const submitOfficialComment = async (e: React.FormEvent) => {
    e.preventDefault()
    const mid = Number(formMovieId.trim())
    if (!Number.isInteger(mid) || mid <= 0) {
      setError('Please enter a valid numeric Movie ID.')
      return
    }
    if (!formContent.trim()) {
      setError('Comment content cannot be empty.')
      return
    }
    setPosting(true)
    setError('')
    try {
      await api.post('/admin/analytics/comments', {
        movie_id: mid,
        movie_title: formMovieTitle.trim() || undefined,
        content: formContent.trim(),
        status: 'visible',
        is_pinned: formPinned,
      })
      setShowPostModal(false)
      setFormMovieId('')
      setFormMovieTitle('')
      setFormContent('')
      setFormPinned(true)
      await load()
    } catch {
      setError('Failed to post official comment.')
    } finally {
      setPosting(false)
    }
  }

  const shown = useMemo(() => {
    const q = search.trim().toLowerCase()
    return items.filter(c => {
      if (filter !== 'all' && c.status !== filter) return false
      if (!q) return true
      return (
        c.content.toLowerCase().includes(q) ||
        (c.movie_title ?? '').toLowerCase().includes(q) ||
        (c.username ?? '').toLowerCase().includes(q) ||
        (c.user_email ?? '').toLowerCase().includes(q) ||
        String(c.movie_id).includes(q)
      )
    })
  }, [items, filter, search])

  return (
    <div className="space-y-6 animate-in">
      <div className="flex flex-wrap items-center justify-between gap-3 border-b border-zinc-200 dark:border-surface-800 pb-4">
        <div>
          <h2 className="text-2xl font-bold text-zinc-900 dark:text-white flex items-center gap-2">
            <MessageSquare className="text-brand-400" /> Comments & Moderation Queue
          </h2>
          <p className="text-xs text-zinc-500 dark:text-surface-400 mt-1">
            Review viewer feedback, resolve AI-flagged comments, and post pinned official notes.
          </p>
        </div>
        <div className="flex items-center gap-2">
          <button
            onClick={() => setShowPostModal(true)}
            className="btn-primary text-sm flex items-center gap-1.5"
          >
            <Plus size={15} /> Post Official Comment
          </button>
          <button onClick={() => load()} className="btn-secondary text-sm flex items-center gap-2">
            <RefreshCw size={14} className={loading ? 'animate-spin' : ''} /> Refresh
          </button>
        </div>
      </div>

      {/* KPI Row */}
      <div className="grid grid-cols-2 sm:grid-cols-5 gap-3">
        <div className="card p-4">
          <div className="text-xs text-surface-400">Total Comments</div>
          <div className="text-2xl font-bold text-white mt-1">{kpis.total}</div>
        </div>
        <div className="card p-4">
          <div className="text-xs text-surface-400">Published</div>
          <div className="text-2xl font-bold text-emerald-400 mt-1">{kpis.published}</div>
        </div>
        <div className="card p-4">
          <div className="text-xs text-surface-400">Pending Review</div>
          <div className="text-2xl font-bold text-amber-400 mt-1">{kpis.pending}</div>
        </div>
        <div className="card p-4">
          <div className="text-xs text-surface-400">Flagged / Reported</div>
          <div className="text-2xl font-bold text-red-400 mt-1">{kpis.flagged}</div>
        </div>
        <div className="card p-4 col-span-2 sm:col-span-1">
          <div className="text-xs text-surface-400">Hidden / Removed</div>
          <div className="text-2xl font-bold text-zinc-300 mt-1">{kpis.moderatedOut}</div>
        </div>
      </div>

      {/* Filters + Search */}
      <div className="flex flex-wrap gap-2 items-center">
        {FILTERS.map(f => (
          <button
            key={f}
            onClick={() => setFilter(f)}
            className={`text-xs px-3 py-1.5 rounded-lg font-medium flex items-center gap-1.5 transition-colors ${
              filter === f
                ? 'bg-brand-500 text-white'
                : 'bg-surface-800 text-surface-300 hover:bg-surface-700'
            }`}
          >
            <span>{f === 'all' ? 'All' : LABEL[f]}</span>
            <span className="px-1.5 py-0.5 rounded bg-black/25 text-[10px]">
              {countByStatus[f] ?? 0}
            </span>
          </button>
        ))}

        <div className="relative ml-auto w-full sm:w-72">
          <Search size={14} className="absolute left-3 top-1/2 -translate-y-1/2 text-surface-400" />
          <input
            value={search}
            onChange={e => setSearch(e.target.value)}
            placeholder="Search comment, movie title, or author..."
            className="input-field w-full pl-9 py-1.5 text-sm"
          />
        </div>
      </div>

      {error && (
        <div className="p-3 rounded-lg bg-red-500/10 border border-red-500/30 text-sm text-red-400">
          {error}
        </div>
      )}

      {!loading && !error && shown.length === 0 && (
        <div className="card p-8 text-center">
          <MessageSquare className="mx-auto text-surface-500 mb-2" size={28} />
          <p className="text-surface-200 font-medium text-sm">
            {items.length === 0
              ? 'No viewer comments submitted yet.'
              : 'No comments match the selected filter or search.'}
          </p>
          <p className="text-surface-400 text-xs mt-1">
            Comments posted from the mobile app or via &ldquo;Post Official Comment&rdquo; appear here automatically.
          </p>
        </div>
      )}

      {/* Comment Cards */}
      <div className="space-y-3">
        {shown.map(c => (
          <div
            key={c.id}
            className={`card p-4 ${c.is_flagged ? 'border border-red-500/50 bg-red-500/5' : ''}`}
          >
            <div className="flex flex-wrap items-center justify-between gap-2 mb-2">
              <div className="flex flex-wrap items-center gap-2 text-xs">
                <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded bg-surface-800 text-white font-medium">
                  <User size={11} className="text-brand-400" />
                  {c.username || c.user_email || (c.user_id ? `User ${c.user_id.slice(0, 8)}` : 'Viewer')}
                </span>
                <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded bg-brand-500/10 text-brand-300 border border-brand-500/20">
                  <Film size={11} />
                  {c.movie_title ? `${c.movie_title} (#${c.movie_id})` : `Movie #${c.movie_id}`}
                </span>
                {c.is_pinned && (
                  <span className="inline-flex items-center gap-1 text-[10px] font-bold uppercase tracking-wider text-brand-300 bg-brand-500/20 px-2 py-0.5 rounded">
                    <Pin size={10} /> Pinned
                  </span>
                )}
                {c.is_flagged && (
                  <span className="inline-flex items-center gap-1 text-[10px] font-bold uppercase tracking-wider text-red-400 bg-red-500/10 px-2 py-0.5 rounded">
                    <AlertTriangle size={10} /> Reported{c.ai_flag_reason ? `: ${c.ai_flag_reason}` : ''}
                  </span>
                )}
              </div>
              <div className="flex items-center gap-2">
                <span className="text-[11px] text-surface-400">
                  {new Date(c.created_at).toLocaleString()}
                </span>
                <span className={`text-[11px] font-semibold px-2 py-0.5 rounded-full ${STATUS_BADGE[c.status] ?? ''}`}>
                  {LABEL[c.status] ?? c.status}
                </span>
              </div>
            </div>

            <p className="text-surface-100 text-sm mb-3 whitespace-pre-wrap leading-relaxed">{c.content}</p>

            <div className="flex flex-wrap items-center gap-2">
              <button
                onClick={() => moderate(c.id, 'visible')}
                className="flex items-center gap-1.5 text-xs px-3 py-1.5 rounded bg-surface-800 hover:bg-emerald-500/20 hover:text-emerald-400 text-surface-300 transition-colors"
              >
                <Check size={14} /> Approve
              </button>
              <button
                onClick={() => moderate(c.id, 'pending')}
                className="flex items-center gap-1.5 text-xs px-3 py-1.5 rounded bg-surface-800 hover:bg-amber-500/20 hover:text-amber-300 text-surface-300 transition-colors"
              >
                <Clock size={14} /> Set Pending
              </button>
              <button
                onClick={() => moderate(c.id, 'hidden')}
                className="flex items-center gap-1.5 text-xs px-3 py-1.5 rounded bg-surface-800 hover:bg-amber-500/20 hover:text-amber-400 text-surface-300 transition-colors"
              >
                <EyeOff size={14} /> Hide
              </button>
              <button
                onClick={() => moderate(c.id, 'deleted')}
                className="flex items-center gap-1.5 text-xs px-3 py-1.5 rounded bg-surface-800 hover:bg-red-500/20 hover:text-red-400 text-surface-300 transition-colors"
              >
                <Trash2 size={14} /> Remove
              </button>
            </div>
          </div>
        ))}
      </div>

      {/* Moderation History */}
      <div className="card p-5 space-y-3">
        <h3 className="text-base font-semibold text-white flex items-center gap-2">
          <History size={16} className="text-brand-400" /> Moderation Audit History
        </h3>
        {history.length === 0 ? (
          <p className="text-xs text-surface-400">No moderation actions recorded yet.</p>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-left text-xs text-surface-300">
              <thead className="border-b border-surface-800 text-surface-400 uppercase">
                <tr>
                  <th className="py-2 pr-4">Comment</th>
                  <th className="py-2 pr-4">Title</th>
                  <th className="py-2 pr-4">Transition</th>
                  <th className="py-2 pr-4">Moderator</th>
                  <th className="py-2">Timestamp</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-surface-800/70">
                {history.map(h => (
                  <tr key={h.id}>
                    <td className="py-2.5 pr-4 font-mono">#{h.comment_id}</td>
                    <td className="py-2.5 pr-4">{h.movie_title ?? (h.movie_id ? `#${h.movie_id}` : '—')}</td>
                    <td className="py-2.5 pr-4">
                      <span className="text-surface-400">
                        {LABEL[h.previous_status ?? ''] ?? h.previous_status ?? '—'}
                      </span>{' '}
                      →{' '}
                      <strong className="text-emerald-400">{LABEL[h.new_status] ?? h.new_status}</strong>
                    </td>
                    <td className="py-2.5 pr-4 text-surface-400">
                      {h.admin_id ? h.admin_id.slice(0, 10) : 'Admin'}
                    </td>
                    <td className="py-2.5 text-surface-400">{new Date(h.created_at).toLocaleString()}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>

      {/* Post Official Comment Modal */}
      {/* Community Safety & Abuse Moderation Queue (Discussions, Collections, Recommendations & User Reports) */}
      <div className="card p-5 space-y-4">
        <div className="flex flex-wrap items-center justify-between gap-2">
          <div>
            <h2 className="text-base font-bold text-white flex items-center gap-2">
              <AlertTriangle size={16} className="text-amber-400" />
              Community Safety &amp; Anti-Spam Queue ({communityReports.length} open)
            </h2>
            <p className="text-xs text-surface-400 mt-0.5">
              Review user-reported and auto-flagged discussions, public collections, recommendations, and harassment reports.
            </p>
          </div>
          <button onClick={() => load()} className="btn-secondary text-xs flex items-center gap-1.5">
            <RefreshCw size={12} /> Refresh Queue
          </button>
        </div>

        {communityReports.length === 0 ? (
          <div className="p-6 text-center rounded-xl bg-surface-900/50 border border-surface-800 text-xs text-surface-400">
            No open community spam, harassment, or abuse reports right now.
          </div>
        ) : (
          <div className="space-y-2.5">
            {communityReports.map(rep => (
              <div
                key={rep.id}
                className="p-3.5 rounded-xl bg-surface-900/70 border border-surface-800 flex flex-wrap items-center justify-between gap-3"
              >
                <div className="space-y-1 min-w-0 flex-1">
                  <div className="flex flex-wrap items-center gap-2 text-xs">
                    <span className="px-2 py-0.5 rounded bg-red-500/15 text-red-400 border border-red-500/30 font-semibold uppercase text-[10px]">
                      {rep.category.replace('_', ' ')}
                    </span>
                    <span className="px-2 py-0.5 rounded bg-purple-500/15 text-purple-300 text-[10px] uppercase font-semibold">
                      {rep.target_type}
                    </span>
                    {rep.auto_flagged && (
                      <span className="px-2 py-0.5 rounded bg-amber-500/15 text-amber-300 text-[10px] font-semibold">
                        AUTO-FLAGGED
                      </span>
                    )}
                    <span className="text-surface-400">
                      Reported by <strong className="text-surface-200">{rep.reporter_name}</strong>
                    </span>
                  </div>
                  <p className="text-xs text-surface-200">{rep.details || `Target ID: ${rep.target_id}`}</p>
                </div>
                <div className="flex items-center gap-1.5">
                  {(['approve', 'hide', 'remove', 'dismiss'] as const).map(act => (
                    <button
                      key={act}
                      disabled={resolvingReportId === rep.id}
                      onClick={async () => {
                        setResolvingReportId(rep.id)
                        try {
                          await api.post(`/community/admin/moderation/${rep.id}/resolve`, {
                            action: act,
                            resolution_notes: `Resolved via Admin CMS (${act})`,
                          })
                          setCommunityReports(prev => prev.filter(r => r.id !== rep.id))
                        } finally {
                          setResolvingReportId(null)
                        }
                      }}
                      className={`px-2.5 py-1 rounded-lg text-[11px] font-semibold capitalize border transition ${
                        act === 'approve'
                          ? 'bg-emerald-500/15 text-emerald-400 border-emerald-500/30 hover:bg-emerald-500/25'
                          : act === 'hide'
                          ? 'bg-amber-500/15 text-amber-400 border-amber-500/30 hover:bg-amber-500/25'
                          : act === 'remove'
                          ? 'bg-red-500/15 text-red-400 border-red-500/30 hover:bg-red-500/25'
                          : 'bg-zinc-500/15 text-zinc-300 border-zinc-500/30 hover:bg-zinc-500/25'
                      }`}
                    >
                      {act}
                    </button>
                  ))}
                </div>
              </div>
            ))}
          </div>
        )}
      </div>

      {/* Post Official Comment Modal */}
      {showPostModal && (
        <div className="fixed inset-0 z-50 bg-black/70 backdrop-blur-sm flex items-center justify-center p-4">
          <div className="card w-full max-w-lg p-6 space-y-4">
            <div className="flex items-center justify-between border-b border-surface-800 pb-3">
              <h3 className="text-lg font-bold text-white flex items-center gap-2">
                <MessageSquare size={18} className="text-brand-400" /> Post Official Comment
              </h3>
              <button onClick={() => setShowPostModal(false)} className="text-surface-400 hover:text-white">
                <X size={18} />
              </button>
            </div>
            <form onSubmit={submitOfficialComment} className="space-y-4">
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                <div>
                  <label className="text-xs text-surface-300 block mb-1">Movie ID *</label>
                  <input
                    required
                    type="number"
                    min={1}
                    value={formMovieId}
                    onChange={e => setFormMovieId(e.target.value)}
                    placeholder="e.g. 27205"
                    className="input-field w-full text-sm"
                  />
                </div>
                <div>
                  <label className="text-xs text-surface-300 block mb-1">Movie Title (Optional)</label>
                  <input
                    value={formMovieTitle}
                    onChange={e => setFormMovieTitle(e.target.value)}
                    placeholder="e.g. Inception"
                    className="input-field w-full text-sm"
                  />
                </div>
              </div>
              <div>
                <label className="text-xs text-surface-300 block mb-1">Comment Content *</label>
                <textarea
                  required
                  rows={4}
                  value={formContent}
                  onChange={e => setFormContent(e.target.value)}
                  placeholder="Write an official announcement or discussion prompt..."
                  className="input-field w-full text-sm"
                />
              </div>
              <label className="flex items-center gap-2 text-xs text-surface-200 cursor-pointer">
                <input
                  type="checkbox"
                  checked={formPinned}
                  onChange={e => setFormPinned(e.target.checked)}
                  className="rounded border-surface-600"
                />
                Pin this comment to top of movie thread
              </label>
              <div className="flex justify-end gap-2 pt-2">
                <button
                  type="button"
                  onClick={() => setShowPostModal(false)}
                  className="btn-secondary text-sm"
                >
                  Cancel
                </button>
                <button type="submit" disabled={posting} className="btn-primary text-sm">
                  {posting ? 'Publishing...' : 'Publish Comment'}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}
    </div>
  )
}
