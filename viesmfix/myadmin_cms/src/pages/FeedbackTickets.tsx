import { useCallback, useEffect, useMemo, useState } from 'react'
import {
  Ticket,
  Search,
  RefreshCw,
  AlertCircle,
  CheckCircle,
  Clock,
  User,
  Send,
  X,
  Sparkles,
} from 'lucide-react'
import { api } from '@/lib/api'

interface Feedback {
  id: string
  user_id: string | null
  username?: string | null
  user_email?: string | null
  category: string
  subject: string
  message: string
  status: 'Open' | 'In Progress' | 'Resolved' | string
  priority: 'Low' | 'Normal' | 'High' | 'Urgent' | string
  ai_sentiment: string | null
  created_at: string
}

const STATUS_FILTERS = ['All', 'Open', 'In Progress', 'Resolved'] as const
const STATUS_OPTIONS = ['Open', 'In Progress', 'Resolved'] as const
const PRIORITY_OPTIONS = ['Low', 'Normal', 'High', 'Urgent'] as const

const PRIORITY_STYLE: Record<string, string> = {
  Urgent: 'text-red-400 bg-red-500/15 border border-red-500/30',
  High: 'text-orange-400 bg-orange-500/15 border border-orange-500/30',
  Normal: 'text-blue-400 bg-blue-500/15 border border-blue-500/30',
  Low: 'text-surface-300 bg-surface-500/15 border border-surface-500/30',
}

export default function FeedbackTickets() {
  const [tickets, setTickets] = useState<Feedback[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState('')
  const [needsSync, setNeedsSync] = useState(false)
  const [notice, setNotice] = useState('')
  const [searchTerm, setSearchTerm] = useState('')
  const [statusFilter, setStatusFilter] = useState<(typeof STATUS_FILTERS)[number]>('All')
  const [replyTarget, setReplyTarget] = useState<Feedback | null>(null)
  const [replyMessage, setReplyMessage] = useState('')
  const [sendingReply, setSendingReply] = useState(false)

  const fetchTickets = useCallback(async (silent = false) => {
    if (!silent) setLoading(true)
    setError('')
    try {
      const response = await api.get<Feedback[]>('/admin/feedback/tickets')
      setTickets(Array.isArray(response.data) ? response.data : [])
      setNeedsSync(false)
    } catch {
      setNeedsSync(true)
    } finally {
      if (!silent) setLoading(false)
    }
  }, [])

  useEffect(() => {
    fetchTickets()
  }, [fetchTickets])

  useEffect(() => {
    if (!needsSync) return
    const timer = window.setTimeout(() => {
      fetchTickets(true)
    }, 3000)
    return () => window.clearTimeout(timer)
  }, [needsSync, fetchTickets])

  const kpis = useMemo(() => {
    const open = tickets.filter(t => t.status === 'Open').length
    const inProgress = tickets.filter(t => t.status === 'In Progress').length
    const resolved = tickets.filter(t => t.status === 'Resolved').length
    return { total: tickets.length, open, inProgress, resolved }
  }, [tickets])

  const countByStatus = useMemo(() => {
    return {
      All: tickets.length,
      Open: kpis.open,
      'In Progress': kpis.inProgress,
      Resolved: kpis.resolved,
    }
  }, [tickets.length, kpis])

  const updateTicket = async (
    ticket: Feedback,
    patch: { status?: string; priority?: string }
  ) => {
    const nextStatus = patch.status ?? ticket.status ?? 'Open'
    const nextPriority = patch.priority ?? ticket.priority ?? 'Normal'
    setError('')
    setNotice('')
    try {
      await api.put(`/admin/feedback/tickets/${ticket.id}`, {
        status: nextStatus,
        priority: nextPriority,
      })
      setTickets(prev =>
        prev.map(t =>
          t.id === ticket.id
            ? { ...t, status: nextStatus, priority: nextPriority }
            : t
        )
      )
      setNotice(`Updated ticket "${ticket.subject}".`)
    } catch {
      setError(`Could not update ticket "${ticket.subject}".`)
    }
  }

  const submitReply = async (e: React.FormEvent) => {
    e.preventDefault()
    if (!replyTarget || !replyMessage.trim()) return
    setSendingReply(true)
    setError('')
    setNotice('')
    try {
      await api.post(`/admin/feedback/tickets/${replyTarget.id}/reply`, {
        message: replyMessage.trim(),
      })
      const repliedId = replyTarget.id
      const repliedSubject = replyTarget.subject
      setTickets(prev =>
        prev.map(t =>
          t.id === repliedId && t.status === 'Open'
            ? { ...t, status: 'In Progress' }
            : t
        )
      )
      setReplyTarget(null)
      setReplyMessage('')
      setNotice(`Reply sent for "${repliedSubject}". The user will see it in Notifications.`)
    } catch {
      setError('Failed to send reply. Please check backend connection.')
    } finally {
      setSendingReply(false)
    }
  }

  const filteredTickets = useMemo(() => {
    const q = searchTerm.trim().toLowerCase()
    return tickets.filter(t => {
      if (statusFilter !== 'All' && t.status !== statusFilter) return false
      if (!q) return true
      return (
        t.subject.toLowerCase().includes(q) ||
        t.message.toLowerCase().includes(q) ||
        t.category.toLowerCase().includes(q) ||
        (t.username ?? '').toLowerCase().includes(q) ||
        (t.user_email ?? '').toLowerCase().includes(q) ||
        (t.user_id ?? '').toLowerCase().includes(q)
      )
    })
  }, [tickets, statusFilter, searchTerm])

  const getStatusIcon = (status: string) => {
    switch (status) {
      case 'Open':
        return <AlertCircle size={14} className="text-amber-400" />
      case 'In Progress':
        return <Clock size={14} className="text-blue-400" />
      case 'Resolved':
        return <CheckCircle size={14} className="text-emerald-400" />
      default:
        return <AlertCircle size={14} className="text-surface-400" />
    }
  }

  return (
    <div className="space-y-6 animate-in">
      <div className="flex flex-wrap items-center justify-between gap-3 border-b border-zinc-200 dark:border-surface-800 pb-4">
        <div>
          <h2 className="text-2xl font-bold text-zinc-900 dark:text-white flex items-center gap-2">
            <Ticket className="text-brand-400" />
            Feedback &amp; Support Tickets
          </h2>
          <p className="text-xs text-zinc-500 dark:text-surface-400 mt-1">
            View feedback and support requests submitted from the mobile app and reply directly to users.
          </p>
        </div>
        <button
          onClick={() => fetchTickets()}
          className="btn-secondary text-sm flex items-center gap-2"
        >
          <RefreshCw size={14} className={loading ? 'animate-spin' : ''} /> Refresh
        </button>
      </div>

      {/* KPI Row */}
      <div className="grid grid-cols-2 sm:grid-cols-4 gap-3">
        <div className="card p-4">
          <div className="text-xs text-surface-400">Total Feedback</div>
          <div className="text-2xl font-bold text-zinc-900 dark:text-white mt-1">{kpis.total}</div>
        </div>
        <div className="card p-4">
          <div className="text-xs text-surface-400">Open</div>
          <div className="text-2xl font-bold text-amber-400 mt-1">{kpis.open}</div>
        </div>
        <div className="card p-4">
          <div className="text-xs text-surface-400">In Progress</div>
          <div className="text-2xl font-bold text-blue-400 mt-1">{kpis.inProgress}</div>
        </div>
        <div className="card p-4">
          <div className="text-xs text-surface-400">Resolved</div>
          <div className="text-2xl font-bold text-emerald-400 mt-1">{kpis.resolved}</div>
        </div>
      </div>

      {/* Status Filter Pills + Search */}
      <div className="flex flex-wrap items-center gap-2">
        {STATUS_FILTERS.map(st => (
          <button
            key={st}
            onClick={() => setStatusFilter(st)}
            className={`text-xs px-3 py-1.5 rounded-lg font-medium flex items-center gap-1.5 transition-colors ${
              statusFilter === st
                ? 'bg-brand-500 text-white'
                : 'bg-surface-800 text-surface-300 hover:bg-surface-700'
            }`}
          >
            <span>{st}</span>
            <span className="px-1.5 py-0.5 rounded bg-black/25 text-[10px]">
              {countByStatus[st]}
            </span>
          </button>
        ))}

        <div className="relative ml-auto w-full sm:w-80">
          <Search className="absolute left-3 top-1/2 -translate-y-1/2 text-surface-400" size={15} />
          <input
            type="text"
            placeholder="Search subject, message, user, category..."
            value={searchTerm}
            onChange={e => setSearchTerm(e.target.value)}
            className="input-field w-full pl-9 py-1.5 text-sm"
          />
        </div>
      </div>

      {error && (
        <div className="p-3 rounded-lg bg-red-500/10 border border-red-500/30 text-sm text-red-400">
          {error}
        </div>
      )}
      {notice && (
        <div className="p-3 rounded-lg bg-emerald-500/10 border border-emerald-500/30 text-sm text-emerald-400">
          {notice}
        </div>
      )}

      {!loading && !error && filteredTickets.length === 0 ? (
        <div className="card p-8 text-center">
          <Ticket className="mx-auto text-surface-500 mb-2" size={28} />
          <p className="text-surface-200 font-medium text-sm">
            {tickets.length === 0
              ? 'No user feedback or support tickets submitted yet.'
              : 'No tickets match your selected filter or search.'}
          </p>
          <p className="text-surface-400 text-xs mt-1">
            Feedback submitted from Profile → Contact Admin in the mobile app appears here automatically.
          </p>
        </div>
      ) : (
        <div className="space-y-3">
          {loading ? (
            <div className="card p-8 text-center text-surface-400 text-sm">
              Loading feedback tickets...
            </div>
          ) : (
            filteredTickets.map(ticket => (
              <div key={ticket.id} className="card p-4 space-y-3">
                <div className="flex flex-wrap items-start justify-between gap-3">
                  <div className="space-y-1 flex-1 min-w-[240px]">
                    <div className="flex flex-wrap items-center gap-2">
                      <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded bg-surface-800 text-white text-xs font-medium">
                        <User size={11} className="text-brand-400" />
                        {ticket.username ||
                          ticket.user_email ||
                          (ticket.user_id ? `User ${ticket.user_id.slice(0, 8)}` : 'Guest')}
                      </span>
                      {ticket.user_email && ticket.username && (
                        <span className="text-xs text-surface-400">{ticket.user_email}</span>
                      )}
                      <span className="px-2 py-0.5 rounded-full text-[11px] font-medium bg-surface-800 text-surface-200 border border-surface-700">
                        {ticket.category}
                      </span>
                      {ticket.ai_sentiment && (
                        <span className="inline-flex items-center gap-1 text-[11px] text-brand-300 bg-brand-500/10 border border-brand-500/20 px-2 py-0.5 rounded">
                          <Sparkles size={10} /> {ticket.ai_sentiment}
                        </span>
                      )}
                    </div>

                    <h3 className="text-base font-semibold text-zinc-900 dark:text-white pt-1">
                      {ticket.subject}
                    </h3>
                    <p className="text-sm text-zinc-600 dark:text-surface-200 whitespace-pre-wrap">
                      {ticket.message}
                    </p>
                    <p className="text-[11px] text-surface-500">
                      Submitted{' '}
                      {ticket.created_at
                        ? new Date(ticket.created_at).toLocaleString()
                        : '—'}
                    </p>
                  </div>

                  {/* Controls */}
                  <div className="flex flex-wrap items-center gap-2 shrink-0">
                    <div className="flex items-center gap-1.5 bg-surface-900/70 border border-surface-700 rounded-lg px-2 py-1">
                      {getStatusIcon(ticket.status)}
                      <select
                        value={ticket.status}
                        onChange={e => updateTicket(ticket, { status: e.target.value })}
                        className="bg-transparent text-xs font-medium text-white focus:outline-none cursor-pointer"
                        aria-label="Ticket status"
                      >
                        {STATUS_OPTIONS.map(opt => (
                          <option key={opt} value={opt} className="bg-surface-900 text-white">
                            {opt}
                          </option>
                        ))}
                      </select>
                    </div>

                    <select
                      value={ticket.priority || 'Normal'}
                      onChange={e => updateTicket(ticket, { priority: e.target.value })}
                      className={`text-xs font-semibold rounded-lg px-2 py-1 focus:outline-none cursor-pointer ${
                        PRIORITY_STYLE[ticket.priority] ?? PRIORITY_STYLE.Normal
                      }`}
                      aria-label="Ticket priority"
                    >
                      {PRIORITY_OPTIONS.map(opt => (
                        <option key={opt} value={opt} className="bg-surface-900 text-white">
                          {opt}
                        </option>
                      ))}
                    </select>

                    <button
                      onClick={() => {
                        setReplyTarget(ticket)
                        setReplyMessage('')
                      }}
                      className="btn-primary text-xs px-3 py-1.5 flex items-center gap-1.5"
                    >
                      <Send size={12} /> Reply
                    </button>
                  </div>
                </div>
              </div>
            ))
          )}
        </div>
      )}

      {/* Reply Modal */}
      {replyTarget && (
        <div className="fixed inset-0 z-50 bg-black/70 flex items-center justify-center p-4">
          <form
            onSubmit={submitReply}
            className="card w-full max-w-lg p-5 space-y-4 border border-surface-700"
          >
            <div className="flex items-center justify-between">
              <h3 className="text-base font-bold text-white flex items-center gap-2">
                <Send size={16} className="text-brand-400" />
                Reply to Feedback
              </h3>
              <button
                type="button"
                onClick={() => setReplyTarget(null)}
                className="text-surface-400 hover:text-white"
              >
                <X size={16} />
              </button>
            </div>

            <div className="p-3 rounded-lg bg-surface-900/70 border border-surface-800 space-y-1 text-xs">
              <div className="text-surface-400">
                From:{' '}
                <span className="text-white font-medium">
                  {replyTarget.username || replyTarget.user_email || replyTarget.user_id || 'Guest'}
                </span>{' '}
                • {replyTarget.category}
              </div>
              <div className="font-semibold text-white">{replyTarget.subject}</div>
              <div className="text-surface-300">{replyTarget.message}</div>
            </div>

            <div>
              <label className="text-xs text-surface-400 block mb-1">Your Reply</label>
              <textarea
                rows={4}
                required
                value={replyMessage}
                onChange={e => setReplyMessage(e.target.value)}
                placeholder="Write a helpful response to the user..."
                className="input-field w-full text-sm resize-y"
              />
            </div>

            <div className="flex justify-end gap-2 pt-2">
              <button
                type="button"
                onClick={() => setReplyTarget(null)}
                className="btn-secondary text-sm"
              >
                Cancel
              </button>
              <button
                type="submit"
                disabled={sendingReply}
                className="btn-primary text-sm flex items-center gap-1.5"
              >
                <Send size={13} /> {sendingReply ? 'Sending...' : 'Send Reply'}
              </button>
            </div>
          </form>
        </div>
      )}
    </div>
  )
}
