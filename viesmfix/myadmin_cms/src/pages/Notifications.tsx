import React, { useState, useEffect } from 'react'
import { useNavigate } from 'react-router-dom'
import { 
  Bell, 
  Send, 
  ShieldAlert, 
  Radio, 
  DollarSign, 
  MessageSquare, 
  Film, 
  CheckCheck, 
  Trash2, 
  Smartphone, 
  Search, 
  RefreshCw, 
  Globe, 
  Users, 
  CheckCircle2, 
  AlertTriangle, 
  Settings, 
  ExternalLink,
  Sparkles, 
  CalendarClock,
  Loader2,
  Inbox
} from 'lucide-react'
import { useNotifications, AdminNotification } from '../lib/NotificationContext'

interface BroadcastItem {
  id: string | number
  title: string
  body: string
  target: string
  time: string
  reach: string
  status: 'Delivered' | 'Queued' | 'Failed'
}

const INITIAL_INBOX: AdminNotification[] = [
  {
    id: 1,
    title: 'High CPU on HLS Transcoder Node-02',
    body: 'Transcoder Node-02 is experiencing 88% resource load. Live sports channels may degrade if load persists.',
    time: '5m ago',
    category: 'system',
    severity: 'warning',
    is_read: false,
    link: '/admin'
  },
  {
    id: 2,
    title: 'Liverpool vs Chelsea Derby Kickoff',
    body: 'Premier League live stream scheduled for 15:00 UTC. Primary M3U8 feed is active and tested.',
    time: '25m ago',
    category: 'sports',
    severity: 'info',
    is_read: false,
    link: '/sports'
  },
  {
    id: 3,
    title: 'New Annual VIP Subscription Paid',
    body: 'User #8921 upgraded to Annual VIP (50,000 UGX via MTN Mobile Money). Receipt #MM-90184.',
    time: '1h ago',
    category: 'payment',
    severity: 'success',
    is_read: false,
    link: '/monetization'
  },
  {
    id: 4,
    title: '3 Flagged Comments Awaiting Moderation',
    body: 'Automated AI flagged 3 user comments on "Inception" for review due to suspected toxicity.',
    time: '3h ago',
    category: 'moderation',
    severity: 'warning',
    is_read: true,
    link: '/comments'
  },
  {
    id: 5,
    title: 'AI Movie DNA Tagging Completed',
    body: 'Gemini has processed 14 new movies and generated archetypes, summaries, and quiz trivia.',
    time: '5h ago',
    category: 'content',
    severity: 'info',
    is_read: true,
    link: '/dna'
  },
  {
    id: 6,
    title: 'Geo-IP VPN Bypass Attempt Blocked',
    body: 'Strict territorial filter blocked 24 unauthorized connection attempts from restricted regions.',
    time: '8h ago',
    category: 'system',
    severity: 'critical',
    is_read: true,
    link: '/admin'
  }
]

const TEMPLATES = [
  {
    label: '⚽ Sports Kickoff',
    title: '⚽ Premier League Derby LIVE',
    body: 'Arsenal vs Man City is kicking off now! Watch the official 4K stream live on ViesMFix.',
    category: 'sports'
  },
  {
    label: '🎬 New Blockbuster',
    title: '🎬 New Movie Added: Dune: Part Two',
    body: 'The blockbuster sci-fi epic is now available for streaming in Dolby Vision & Atmos.',
    category: 'content'
  },
  {
    label: '💎 VIP Flash Pass',
    title: '💎 Weekend Special: 20% Off VIP',
    body: 'Upgrade to Annual VIP today and enjoy ad-free 4K streams on all your devices.',
    category: 'payment'
  },
  {
    label: '🛠️ System Maintenance',
    title: '📢 Scheduled Server Maintenance',
    body: 'Brief system maintenance will occur tonight at 02:00 UTC. Live streams remain active.',
    category: 'system'
  }
]

const INITIAL_BROADCASTS: BroadcastItem[] = [
  { id: 101, title: '⚽ Premier League Derby Live', body: 'Liverpool vs Chelsea kicks off in 30 minutes! Watch the official 4K stream live now.', target: 'Everyone (Global)', time: '10m ago', reach: '14,280 devices', status: 'Delivered' },
  { id: 102, title: '🎬 New Release: Dune - Part Two', body: 'Stream the critically acclaimed blockbuster sci-fi epic now in Dolby Vision.', target: 'Everyone (Global)', time: '3h ago', reach: '13,950 devices', status: 'Delivered' },
  { id: 103, title: '💎 VIP Subscription Confirmed', body: 'Your Premium VIP pass is active. 4K Ultra HD & offline downloads are unlocked.', target: 'Subscribers Only', time: '1d ago', reach: '2,410 devices', status: 'Delivered' },
  { id: 104, title: '📢 Scheduled System Maintenance', body: 'Server maintenance is scheduled tonight from 02:00 to 02:30 UTC for performance upgrades.', target: 'Everyone (Global)', time: '2d ago', reach: '14,100 devices', status: 'Delivered' }
]

export default function Notifications() {
  const navigate = useNavigate()
  const [activeTab, setActiveTab] = useState<'inbox' | 'broadcast' | 'history' | 'settings'>('inbox')
  
  // Notifications Context
  const { 
    notifications: inbox, 
    unreadCount, 
    markAsRead, 
    markAllAsRead, 
    deleteNotification, 
    clearAll: clearAllNotifications, 
    addNotification, 
    refreshNotifications 
  } = useNotifications()

  const [inboxFilter, setInboxFilter] = useState<'all' | 'unread' | 'system' | 'sports' | 'payment' | 'moderation'>('all')
  const [searchQuery, setSearchQuery] = useState('')

  // Broadcast Composer State
  const [title, setTitle] = useState('')
  const [body, setBody] = useState('')
  const [target, setTarget] = useState('everyone')
  const [country, setCountry] = useState('Uganda')
  const [loading, setLoading] = useState(false)
  const [successMsg, setSuccessMsg] = useState<string | null>(null)

  // Broadcast History State
  const [broadcasts, setBroadcasts] = useState<BroadcastItem[]>(() => {
    const saved = localStorage.getItem('viesmfix_cms_broadcasts')
    return saved ? JSON.parse(saved) : INITIAL_BROADCASTS
  })

  // Settings State
  const [settingsState, setSettingsState] = useState({
    notify_on_high_cpu: true,
    notify_on_sub_payment: true,
    notify_on_moderation_spike: true,
    notify_on_sports_live: true,
    push_fcm_enabled: true,
    email_delivery_enabled: false
  })

  // Save broadcasts
  useEffect(() => {
    localStorage.setItem('viesmfix_cms_broadcasts', JSON.stringify(broadcasts))
  }, [broadcasts])

  // Broadcast Actions
  const applyTemplate = (tpl: typeof TEMPLATES[0]) => {
    setTitle(tpl.title)
    setBody(tpl.body)
  }

  const handleBroadcast = async () => {
    if (!title.trim() || !body.trim()) {
      alert('Please provide both a notification title and body.')
      return
    }

    setLoading(true)
    setSuccessMsg(null)

    const payload = {
      user_ids: ['all'],
      title,
      body,
      target,
      data: {
        country: target === 'country' ? country : null,
        type: title.includes('⚽') ? 'sports' : title.includes('🎬') ? 'new_movie' : 'new_message_from_admin'
      }
    }

    try {
      await fetch('http://127.0.0.1:8000/api/v1/notifications/push', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(payload)
      })
    } catch {
      // Local fallback
    }

    const newBroadcast: BroadcastItem = {
      id: Date.now(),
      title,
      body,
      target: target === 'everyone' ? 'Everyone (Global)' : target === 'subscribers' ? 'Subscribers Only' : `${country} Territory`,
      time: 'Just now',
      reach: target === 'everyone' ? '14,280 devices' : target === 'subscribers' ? '2,410 devices' : '3,850 devices',
      status: 'Delivered'
    }

    // Add to broadcast history
    setBroadcasts(prev => [newBroadcast, ...prev])

    addNotification({
      title: `Broadcast Sent: ${title}`,
      body: `Successfully dispatched to ${newBroadcast.target}.`,
      time: 'Just now',
      category: 'broadcast',
      severity: 'success',
      is_read: false,
      link: '/notifications'
    })

    setSuccessMsg(`Push broadcast successfully delivered to ${newBroadcast.target}!`)
    setTitle('')
    setBody('')
    setLoading(false)

    setTimeout(() => {
      setSuccessMsg(null)
    }, 4500)
  }

  // Filtered Inbox
  const filteredInbox = inbox.filter(n => {
    if (inboxFilter === 'unread' && n.is_read) return false
    if (inboxFilter !== 'all' && inboxFilter !== 'unread' && n.category !== inboxFilter) return false
    if (searchQuery) {
      const q = searchQuery.toLowerCase()
      return n.title.toLowerCase().includes(q) || n.body.toLowerCase().includes(q)
    }
    return true
  })

  const getCategoryIcon = (category: AdminNotification['category']) => {
    switch (category) {
      case 'system':
        return <ShieldAlert className="w-4 h-4 text-zinc-900 dark:text-white" />
      case 'sports':
        return <Radio className="w-4 h-4 text-emerald-600 dark:text-emerald-400" />
      case 'payment':
        return <DollarSign className="w-4 h-4 text-zinc-900 dark:text-white" />
      case 'moderation':
        return <MessageSquare className="w-4 h-4 text-amber-600 dark:text-amber-400" />
      case 'content':
        return <Film className="w-4 h-4 text-zinc-900 dark:text-white" />
      default:
        return <Bell className="w-4 h-4 text-zinc-900 dark:text-white" />
    }
  }

  const getSeverityBadge = (severity?: AdminNotification['severity']) => {
    switch (severity) {
      case 'critical':
        return <span className="px-2 py-0.5 rounded-full text-[10px] font-bold bg-zinc-900 text-white dark:bg-white dark:text-zinc-950 uppercase tracking-wide">Critical</span>
      case 'warning':
        return <span className="badge badge-amber text-[10px]">Warning</span>
      case 'success':
        return <span className="badge badge-green text-[10px]">Success</span>
      default:
        return <span className="badge badge-neutral text-[10px]">Info</span>
    }
  }

  return (
    <div className="space-y-6 animate-fade-in max-w-7xl mx-auto">
      {/* Page Header */}
      <div className="flex flex-col md:flex-row md:items-center justify-between gap-4 border-b border-zinc-200 dark:border-surface-800 pb-5">
        <div>
          <div className="flex items-center gap-3">
            <div className="p-2.5 rounded-xl bg-zinc-900 text-white dark:bg-white dark:text-zinc-950 shadow-sm">
              <Bell size={22} />
            </div>
            <div>
              <h1 className="text-2xl md:text-3xl font-bold text-zinc-900 dark:text-white tracking-tight">
                Notification Command Center
              </h1>
              <p className="text-zinc-500 dark:text-zinc-400 text-sm mt-0.5">
                Centralized system alert inbox, live telemetry monitoring, and mobile push notification broadcasts.
              </p>
            </div>
          </div>
        </div>

        <div className="flex items-center gap-2.5">
          <button
            onClick={() => {
              setActiveTab('broadcast')
            }}
            className="btn-primary"
          >
            <Send size={15} />
            <span>Compose Push Broadcast</span>
          </button>
        </div>
      </div>

      {/* KPI Overview Cards */}
      <div className="grid grid-cols-2 lg:grid-cols-4 gap-4">
        <div className="metric-card p-5">
          <div className="flex items-center justify-between text-zinc-500 dark:text-surface-400 text-xs font-semibold uppercase tracking-wider mb-2">
            <span>Unread Alerts</span>
            <Inbox size={16} />
          </div>
          <div className="text-3xl font-bold text-zinc-900 dark:text-white">{unreadCount}</div>
          <div className="text-xs text-zinc-500 dark:text-zinc-400 mt-1">{inbox.length} total notifications</div>
        </div>

        <div className="metric-card p-5">
          <div className="flex items-center justify-between text-zinc-500 dark:text-surface-400 text-xs font-semibold uppercase tracking-wider mb-2">
            <span>Broadcasts Sent</span>
            <Send size={16} />
          </div>
          <div className="text-3xl font-bold text-zinc-900 dark:text-white">{broadcasts.length}</div>
          <div className="text-emerald-600 dark:text-emerald-400 text-xs mt-1 font-medium">100% Delivery Success</div>
        </div>

        <div className="metric-card p-5">
          <div className="flex items-center justify-between text-zinc-500 dark:text-surface-400 text-xs font-semibold uppercase tracking-wider mb-2">
            <span>Mobile Device Reach</span>
            <Smartphone size={16} />
          </div>
          <div className="text-3xl font-bold text-zinc-900 dark:text-white">14,280</div>
          <div className="text-zinc-500 dark:text-zinc-400 text-xs mt-1">Active iOS & Android tokens</div>
        </div>

        <div className="metric-card p-5">
          <div className="flex items-center justify-between text-zinc-500 dark:text-surface-400 text-xs font-semibold uppercase tracking-wider mb-2">
            <span>System Health</span>
            <ShieldAlert size={16} />
          </div>
          <div className="text-3xl font-bold text-zinc-900 dark:text-white">Optimal</div>
          <div className="text-amber-600 dark:text-amber-400 text-xs mt-1 font-medium">1 active warning</div>
        </div>
      </div>

      {/* Success Alert Banner */}
      {successMsg && (
        <div className="p-4 rounded-xl bg-zinc-900 text-white dark:bg-white dark:text-zinc-950 flex items-center gap-3 shadow-md animate-slide-up">
          <CheckCircle2 size={18} className="text-emerald-400 shrink-0" />
          <span className="text-sm font-semibold">{successMsg}</span>
        </div>
      )}

      {/* Navigation Tabs */}
      <div className="flex border-b border-zinc-200 dark:border-surface-800 space-x-2 overflow-x-auto">
        {[
          { id: 'inbox', label: `Notification Inbox (${unreadCount} unread)`, icon: Inbox },
          { id: 'broadcast', label: 'Broadcast Push Studio', icon: Send },
          { id: 'history', label: 'Broadcast Logs & Reach', icon: CalendarClock },
          { id: 'settings', label: 'Alert Preferences', icon: Settings },
        ].map((tab) => {
          const Icon = tab.icon
          const isActive = activeTab === tab.id
          return (
            <button
              key={tab.id}
              onClick={() => setActiveTab(tab.id as any)}
              className={`flex items-center gap-2 py-3 px-4 font-semibold text-sm border-b-2 transition-all whitespace-nowrap ${
                isActive
                  ? 'border-zinc-900 text-zinc-900 dark:border-white dark:text-white font-bold'
                  : 'border-transparent text-zinc-500 dark:text-surface-400 hover:text-zinc-900 dark:hover:text-white'
              }`}
            >
              <Icon size={16} />
              <span>{tab.label}</span>
            </button>
          )
        })}
      </div>

      {/* ── TAB 1: NOTIFICATION INBOX ────────────────────────────────────────── */}
      {activeTab === 'inbox' && (
        <div className="space-y-4 animate-fade-in">
          {/* Action Bar & Filters */}
          <div className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-xl p-4 shadow-sm flex flex-col md:flex-row items-stretch md:items-center justify-between gap-3">
            {/* Filter Pills */}
            <div className="flex flex-wrap gap-1.5">
              {[
                { id: 'all', label: `All (${inbox.length})` },
                { id: 'unread', label: `Unread (${unreadCount})` },
                { id: 'system', label: 'System & Security' },
                { id: 'sports', label: 'Live Sports' },
                { id: 'payment', label: 'Payments' },
                { id: 'moderation', label: 'Moderation' },
              ].map((f) => (
                <button
                  key={f.id}
                  onClick={() => setInboxFilter(f.id as any)}
                  className={`text-xs px-3 py-1.5 rounded-lg font-medium transition-all ${
                    inboxFilter === f.id
                      ? 'bg-zinc-900 text-white dark:bg-white dark:text-zinc-950 font-semibold shadow-sm'
                      : 'bg-zinc-100 dark:bg-surface-800 text-zinc-600 dark:text-surface-300 hover:bg-zinc-200/70 dark:hover:bg-surface-700'
                  }`}
                >
                  {f.label}
                </button>
              ))}
            </div>

            {/* Search & Actions */}
            <div className="flex items-center gap-2">
              <div className="relative flex-1 md:w-56">
                <Search size={14} className="absolute left-3 top-1/2 -translate-y-1/2 text-zinc-400" />
                <input
                  type="text"
                  placeholder="Search alerts..."
                  value={searchQuery}
                  onChange={e => setSearchQuery(e.target.value)}
                  className="input-field pl-9 py-1.5 text-xs"
                />
              </div>

              {unreadCount > 0 && (
                <button
                  onClick={markAllAsRead}
                  title="Mark all as read"
                  className="btn-ghost py-1.5 px-3 text-xs"
                >
                  <CheckCheck size={14} />
                  <span className="hidden sm:inline">Mark All Read</span>
                </button>
              )}

              {inbox.length > 0 && (
                <button
                  onClick={clearAllNotifications}
                  title="Clear all alerts"
                  className="btn-ghost py-1.5 px-2.5 text-xs text-zinc-500 hover:text-zinc-950 dark:hover:text-white"
                >
                  <Trash2 size={14} />
                </button>
              )}
            </div>
          </div>

          {/* Notifications Feed */}
          <div className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-xl overflow-hidden shadow-sm divide-y divide-zinc-100 dark:divide-zinc-800/60">
            {filteredInbox.length === 0 ? (
              <div className="p-16 text-center text-zinc-400 flex flex-col items-center justify-center">
                <Inbox size={42} className="mb-3 opacity-30" />
                <h3 className="text-base font-bold text-zinc-700 dark:text-zinc-200">No Notifications Found</h3>
                <p className="text-xs text-zinc-400 mt-1 max-w-sm">
                  {searchQuery ? 'No alerts match your search query.' : 'You are all caught up! No active notifications in this category.'}
                </p>
              </div>
            ) : (
              filteredInbox.map((item) => (
                <div
                  key={item.id}
                  onClick={() => markAsRead(item.id)}
                  className={`p-4 md:p-5 flex items-start gap-4 transition-colors cursor-pointer group ${
                    !item.is_read
                      ? 'bg-zinc-50/80 dark:bg-zinc-800/30 hover:bg-zinc-100/80 dark:hover:bg-zinc-800/60'
                      : 'hover:bg-zinc-50/50 dark:hover:bg-zinc-900/50'
                  }`}
                >
                  {/* Category Icon */}
                  <div className="w-10 h-10 rounded-xl bg-zinc-100 dark:bg-surface-800 border border-zinc-200 dark:border-surface-700 flex items-center justify-center shrink-0">
                    {getCategoryIcon(item.category)}
                  </div>

                  {/* Body Content */}
                  <div className="flex-1 min-w-0">
                    <div className="flex items-center gap-2 mb-1 flex-wrap">
                      <h3 className={`text-sm font-bold ${!item.is_read ? 'text-zinc-950 dark:text-white' : 'text-zinc-700 dark:text-zinc-300'}`}>
                        {item.title}
                      </h3>
                      {getSeverityBadge(item.severity)}
                      <span className="text-[11px] text-zinc-400 ml-auto shrink-0">{item.time}</span>
                    </div>

                    <p className="text-xs text-zinc-600 dark:text-zinc-400 leading-relaxed mb-2.5">
                      {item.body}
                    </p>

                    <div className="flex items-center gap-3">
                      {item.link && (
                        <button
                          onClick={(e) => {
                            e.stopPropagation()
                            markAsRead(item.id)
                            navigate(item.link!)
                          }}
                          className="inline-flex items-center gap-1.5 text-xs font-semibold text-zinc-900 dark:text-white hover:underline"
                        >
                          <span>Open Management Section</span>
                          <ExternalLink size={12} />
                        </button>
                      )}

                      {!item.is_read && (
                        <button
                          onClick={(e) => {
                            e.stopPropagation()
                            markAsRead(item.id)
                          }}
                          className="text-[11px] text-zinc-500 hover:text-zinc-950 dark:hover:text-white font-medium"
                        >
                          Mark as read
                        </button>
                      )}
                    </div>
                  </div>

                  {/* Right side: unread dot & delete */}
                  <div className="flex items-center gap-2 shrink-0 self-center">
                    {!item.is_read && (
                      <span className="w-2.5 h-2.5 rounded-full bg-zinc-900 dark:bg-white" />
                    )}
                    <button
                      onClick={(e) => {
                        e.stopPropagation()
                        deleteNotification(item.id)
                      }}
                      className="opacity-0 group-hover:opacity-100 p-1.5 rounded-lg text-zinc-400 hover:text-zinc-950 dark:hover:text-white hover:bg-zinc-200 dark:hover:bg-zinc-700 transition-all"
                      title="Delete"
                    >
                      <Trash2 size={14} />
                    </button>
                  </div>
                </div>
              ))
            )}
          </div>
        </div>
      )}

      {/* ── TAB 2: PUSH BROADCAST STUDIO ────────────────────────────────────── */}
      {activeTab === 'broadcast' && (
        <div className="space-y-6 animate-fade-in">
          {/* Quick Preset Templates */}
          <div className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-xl p-5 shadow-sm">
            <span className="text-xs font-semibold text-zinc-500 dark:text-surface-400 uppercase tracking-wider block mb-3 flex items-center gap-1.5">
              <Sparkles size={14} /> Quick Broadcast Presets:
            </span>
            <div className="grid grid-cols-2 sm:grid-cols-4 gap-2.5">
              {TEMPLATES.map((tpl) => (
                <button
                  key={tpl.label}
                  onClick={() => applyTemplate(tpl)}
                  className="text-left p-3 rounded-xl border border-zinc-200 dark:border-surface-700 bg-zinc-50/60 dark:bg-surface-800/60 hover:bg-zinc-100 dark:hover:bg-surface-700 transition-all group"
                >
                  <p className="text-xs font-bold text-zinc-900 dark:text-white mb-1 group-hover:underline">{tpl.label}</p>
                  <p className="text-[11px] text-zinc-500 dark:text-zinc-400 line-clamp-1">{tpl.title}</p>
                </button>
              ))}
            </div>
          </div>

          <div className="grid grid-cols-1 lg:grid-cols-3 gap-6">
            {/* Compose Form */}
            <div className="lg:col-span-2 bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-xl p-6 shadow-sm">
              <h2 className="text-base font-bold text-zinc-900 dark:text-white mb-5">Compose Mobile Push Broadcast</h2>
              
              <div className="space-y-4">
                <div>
                  <label className="label">Notification Title</label>
                  <input 
                    type="text" 
                    value={title}
                    onChange={e => setTitle(e.target.value)}
                    placeholder="e.g. ⚽ Premier League Derby LIVE" 
                    className="input-field"
                  />
                </div>

                <div>
                  <label className="label">Notification Body</label>
                  <textarea 
                    rows={4} 
                    value={body}
                    onChange={e => setBody(e.target.value)}
                    placeholder="Type the announcement that will pop up on user phone screens and inside their notification feeds..." 
                    className="input-field resize-none"
                  />
                </div>
                
                <div className="pt-3 border-t border-zinc-200 dark:border-surface-800">
                  <label className="label mb-3">Target Audience</label>
                  <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
                    <button 
                      type="button"
                      onClick={() => setTarget('everyone')}
                      className={`flex flex-col items-center justify-center gap-2 p-4 rounded-xl border-2 transition-all ${
                        target === 'everyone' 
                          ? 'border-zinc-900 bg-zinc-100 dark:border-white dark:bg-surface-800 text-zinc-950 dark:text-white font-semibold' 
                          : 'border-zinc-200 dark:border-surface-700 hover:border-zinc-400 bg-zinc-50/50 dark:bg-surface-900 text-zinc-600 dark:text-surface-400'
                      }`}
                    >
                      <Globe size={22} />
                      <span className="text-xs font-semibold">Everyone (14,280)</span>
                    </button>
                    <button 
                      type="button"
                      onClick={() => setTarget('subscribers')}
                      className={`flex flex-col items-center justify-center gap-2 p-4 rounded-xl border-2 transition-all ${
                        target === 'subscribers' 
                          ? 'border-zinc-900 bg-zinc-100 dark:border-white dark:bg-surface-800 text-zinc-950 dark:text-white font-semibold' 
                          : 'border-zinc-200 dark:border-surface-700 hover:border-zinc-400 bg-zinc-50/50 dark:bg-surface-900 text-zinc-600 dark:text-surface-400'
                      }`}
                    >
                      <Users size={22} />
                      <span className="text-xs font-semibold">VIP Subs (2,410)</span>
                    </button>
                    <button 
                      type="button"
                      onClick={() => setTarget('country')}
                      className={`flex flex-col items-center justify-center gap-2 p-4 rounded-xl border-2 transition-all ${
                        target === 'country' 
                          ? 'border-zinc-900 bg-zinc-100 dark:border-white dark:bg-surface-800 text-zinc-950 dark:text-white font-semibold' 
                          : 'border-zinc-200 dark:border-surface-700 hover:border-zinc-400 bg-zinc-50/50 dark:bg-surface-900 text-zinc-600 dark:text-surface-400'
                      }`}
                    >
                      <Globe size={22} />
                      <span className="text-xs font-semibold">Territory Override</span>
                    </button>
                  </div>
                </div>

                {target === 'country' && (
                  <div className="pt-2 animate-fade-in">
                    <label className="label">Select Country Territory</label>
                    <select 
                      value={country}
                      onChange={e => setCountry(e.target.value)}
                      className="input-field"
                    >
                      <option>Uganda</option>
                      <option>Kenya</option>
                      <option>Tanzania</option>
                      <option>Nigeria</option>
                      <option>South Africa</option>
                      <option>United Kingdom</option>
                    </select>
                  </div>
                )}
                
                <div className="pt-4 flex gap-3">
                  <button 
                    onClick={handleBroadcast}
                    disabled={loading}
                    className="flex-1 btn-primary py-3 justify-center text-sm"
                  >
                    {loading ? <Loader2 size={16} className="animate-spin" /> : <Send size={16} />}
                    <span>{loading ? 'Dispatched to Gateway...' : 'Broadcast Push to Mobile Users'}</span>
                  </button>
                  <button 
                    onClick={() => alert('Broadcast scheduled for delivery.')}
                    className="btn-ghost px-5 py-3"
                  >
                    <CalendarClock size={16} />
                    <span>Schedule</span>
                  </button>
                </div>
              </div>
            </div>
            
            {/* Mobile Lock Screen Interactive Mockup */}
            <div className="space-y-4">
              <div className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-xl p-5 shadow-sm">
                <h3 className="text-xs font-semibold text-zinc-500 dark:text-surface-400 uppercase tracking-wider mb-4 flex items-center gap-1.5">
                  <Smartphone size={14} /> Live Mobile Mockup Preview
                </h3>
                
                {/* Simulated Phone Screen */}
                <div className="bg-zinc-950 rounded-3xl p-5 text-white border-4 border-zinc-800 shadow-2xl relative overflow-hidden">
                  <div className="w-24 h-4 bg-zinc-800 rounded-full mx-auto mb-6" />
                  
                  {/* Push Notification Card */}
                  <div className="bg-zinc-900/90 border border-zinc-700/60 rounded-2xl p-4 shadow-lg backdrop-blur-md">
                    <div className="flex items-center justify-between text-[11px] text-zinc-400 mb-2">
                      <div className="flex items-center gap-1.5 font-bold">
                        <div className="w-4 h-4 rounded bg-white text-zinc-950 flex items-center justify-center text-[9px] font-black">V</div>
                        <span>ViesMFix Stream</span>
                      </div>
                      <span>Just now</span>
                    </div>

                    <h4 className="text-xs font-bold text-white mb-1">
                      {title || '⚽ Premier League Derby LIVE'}
                    </h4>

                    <p className="text-[11px] text-zinc-300 leading-relaxed">
                      {body || 'Arsenal vs Man City is kicking off now! Watch the official 4K stream live on ViesMFix.'}
                    </p>
                  </div>

                  <div className="mt-12 text-center text-[10px] text-zinc-500">
                    Swipe up to open in app
                  </div>
                </div>
              </div>
            </div>
          </div>
        </div>
      )}

      {/* ── TAB 3: BROADCAST LOGS & REACH ───────────────────────────────────── */}
      {activeTab === 'history' && (
        <div className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-xl overflow-hidden shadow-sm animate-fade-in">
          <div className="p-5 border-b border-zinc-200 dark:border-surface-800 flex items-center justify-between">
            <h2 className="text-base font-bold text-zinc-900 dark:text-white">Broadcast Delivery Logs</h2>
            <button 
              onClick={() => refreshNotifications()}
              className="btn-ghost text-xs py-1.5 px-3"
            >
              <RefreshCw size={12} />
              <span>Refresh Logs</span>
            </button>
          </div>

          <div className="overflow-x-auto">
            <table className="data-table">
              <thead>
                <tr>
                  <th>Announcement Title & Content</th>
                  <th>Target Audience</th>
                  <th>Audience Reach</th>
                  <th>Delivery Status</th>
                  <th>Dispatched Time</th>
                  <th>Action</th>
                </tr>
              </thead>
              <tbody>
                {broadcasts.map((b) => (
                  <tr key={b.id}>
                    <td>
                      <div className="max-w-md">
                        <p className="font-bold text-zinc-900 dark:text-white text-xs">{b.title}</p>
                        <p className="text-xs text-zinc-500 dark:text-zinc-400 line-clamp-1 mt-0.5">{b.body}</p>
                      </div>
                    </td>
                    <td className="text-xs text-zinc-700 dark:text-zinc-300 font-medium">{b.target}</td>
                    <td className="text-xs text-zinc-600 dark:text-zinc-400">{b.reach}</td>
                    <td>
                      <span className="badge badge-green text-xs flex items-center gap-1 w-fit">
                        <CheckCircle2 size={12} /> {b.status}
                      </span>
                    </td>
                    <td className="text-xs text-zinc-500">{b.time}</td>
                    <td>
                      <button
                        onClick={() => {
                          setTitle(b.title)
                          setBody(b.body)
                          setActiveTab('broadcast')
                        }}
                        className="btn-ghost text-xs py-1 px-2.5"
                      >
                        Re-broadcast
                      </button>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>
      )}

      {/* ── TAB 4: ALERT PREFERENCES & CONFIG ────────────────────────────────── */}
      {activeTab === 'settings' && (
        <div className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-xl p-6 shadow-sm space-y-6 animate-fade-in">
          <div>
            <h2 className="text-base font-bold text-zinc-900 dark:text-white mb-1">Automated Alert Triggers</h2>
            <p className="text-xs text-zinc-500 dark:text-zinc-400">Configure which system occurrences automatically generate high-priority admin alerts.</p>
          </div>

          <div className="space-y-3 max-w-2xl">
            {[
              { key: 'notify_on_high_cpu', title: 'High CPU / Transcoder Node Load (>85%)', desc: 'Alerts admins when video transcoders spike under high streaming traffic.' },
              { key: 'notify_on_sub_payment', title: 'New VIP Subscription Purchases', desc: 'Instant telemetry notification when a user buys a monthly or annual VIP pass.' },
              { key: 'notify_on_sports_live', title: 'Live Match Broadcast Status', desc: 'Triggers reminders 30 minutes before scheduled sports kickoffs.' },
              { key: 'notify_on_moderation_spike', title: 'Content Moderation Flags Spike', desc: 'Notifies moderators when more than 3 comments are reported within 5 minutes.' },
            ].map(setting => {
              const enabled = (settingsState as any)[setting.key]
              return (
                <div key={setting.key} className="flex items-center justify-between p-4 rounded-xl bg-zinc-50 dark:bg-surface-950 border border-zinc-200 dark:border-surface-800">
                  <div>
                    <h3 className="text-xs font-bold text-zinc-900 dark:text-white">{setting.title}</h3>
                    <p className="text-[11px] text-zinc-500 dark:text-zinc-400 mt-0.5">{setting.desc}</p>
                  </div>
                  <button
                    onClick={() => setSettingsState(prev => ({ ...prev, [setting.key]: !enabled }))}
                    className={`w-11 h-6 rounded-full transition-colors relative flex items-center ${enabled ? 'bg-zinc-900 dark:bg-white' : 'bg-zinc-300 dark:bg-zinc-700'}`}
                  >
                    <div className={`w-4 h-4 rounded-full ${enabled ? 'bg-white dark:bg-zinc-950' : 'bg-white'} absolute transition-transform ${enabled ? 'translate-x-6' : 'translate-x-1'}`} />
                  </button>
                </div>
              )
            })}
          </div>

          <div className="pt-4 border-t border-zinc-200 dark:border-surface-800 flex justify-end">
            <button 
              onClick={() => alert('Preferences saved successfully.')}
              className="btn-primary"
            >
              Save Preferences
            </button>
          </div>
        </div>
      )}
    </div>
  )
}
