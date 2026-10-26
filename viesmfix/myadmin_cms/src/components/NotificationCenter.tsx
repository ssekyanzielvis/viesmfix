import React, { useState, useEffect, useRef } from 'react'
import { useNavigate } from 'react-router-dom'
import { 
  Bell, 
  CheckCheck, 
  Trash2, 
  Radio, 
  DollarSign, 
  MessageSquare, 
  ShieldAlert, 
  Film, 
  Send, 
  X,
  ExternalLink
} from 'lucide-react'

export interface NotificationItem {
  id: string | number
  title: string
  body: string
  time: string
  type: 'system' | 'sports' | 'payment' | 'moderation' | 'content' | 'broadcast'
  unread: boolean
  link?: string
}

const DEFAULT_NOTIFICATIONS: NotificationItem[] = [
  {
    id: 'notif-1',
    title: 'High CPU on HLS Transcoder',
    body: 'Transcoder Node-02 is experiencing 88% resource load. Live sports channels may degrade.',
    time: '5m ago',
    type: 'system',
    unread: true,
    link: '/admin'
  },
  {
    id: 'notif-2',
    title: 'Liverpool vs Chelsea Starting Soon',
    body: 'Premier League live stream scheduled for 15:00 UTC. Primary M3U8 feed is active.',
    time: '25m ago',
    type: 'sports',
    unread: true,
    link: '/sports'
  },
  {
    id: 'notif-3',
    title: 'New Annual VIP Subscription',
    body: 'User #8921 upgraded to Annual VIP (50,000 UGX via Mobile Money).',
    time: '1h ago',
    type: 'payment',
    unread: true,
    link: '/monetization'
  },
  {
    id: 'notif-4',
    title: '3 Flagged Comments in Queue',
    body: 'Automated AI detected potential spoilers and toxicity on "Inception".',
    time: '3h ago',
    type: 'moderation',
    unread: false,
    link: '/comments'
  },
  {
    id: 'notif-5',
    title: 'AI Movie DNA Tagging Complete',
    body: 'Gemini has processed 14 new movies and generated archetypes & quizzes.',
    time: '5h ago',
    type: 'content',
    unread: false,
    link: '/dna'
  }
]

import { useNotifications, AdminNotification } from '@/lib/NotificationContext'

interface Props {
  isOpen: boolean
  onClose: () => void
}

export function NotificationCenter({ isOpen, onClose }: Props) {
  const { notifications, unreadCount, markAsRead, markAllAsRead, deleteNotification, clearAll } = useNotifications()
  const [filter, setFilter] = useState<'all' | 'unread' | 'alerts'>('all')
  const panelRef = useRef<HTMLDivElement>(null)
  const navigate = useNavigate()

  // Close on outside click
  useEffect(() => {
    const handleClickOutside = (e: MouseEvent) => {
      if (panelRef.current && !panelRef.current.contains(e.target as Node)) {
        onClose()
      }
    }
    if (isOpen) {
      document.addEventListener('mousedown', handleClickOutside)
    }
    return () => {
      document.removeEventListener('mousedown', handleClickOutside)
    }
  }, [isOpen, onClose])

  if (!isOpen) return null

  const handleNotificationClick = (item: AdminNotification) => {
    markAsRead(item.id)
    if (item.link) {
      navigate(item.link)
      onClose()
    }
  }

  const filteredNotifications = notifications.filter(n => {
    if (filter === 'unread') return !n.is_read
    if (filter === 'alerts') return n.category === 'system' || n.category === 'moderation'
    return true
  })

  const getIcon = (category?: AdminNotification['category']) => {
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

  return (
    <div 
      ref={panelRef}
      className="absolute right-0 top-12 mt-2 w-80 md:w-96 bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800 rounded-2xl shadow-2xl z-50 overflow-hidden flex flex-col animate-slide-up"
      style={{ maxHeight: 'calc(100vh - 80px)' }}
    >
      {/* Header */}
      <div className="p-4 border-b border-zinc-200 dark:border-zinc-800 flex items-center justify-between bg-zinc-50/80 dark:bg-zinc-950/50">
        <div className="flex items-center gap-2">
          <div className="p-1.5 rounded-lg bg-zinc-900 text-white dark:bg-white dark:text-zinc-900">
            <Bell size={15} />
          </div>
          <h2 className="text-sm font-bold text-zinc-900 dark:text-white">Notification Center</h2>
          {unreadCount > 0 && (
            <span className="text-xs px-2 py-0.5 rounded-full bg-zinc-900 text-white dark:bg-white dark:text-zinc-950 font-bold">
              {unreadCount}
            </span>
          )}
        </div>
        <div className="flex items-center gap-1">
          {unreadCount > 0 && (
            <button 
              onClick={markAllAsRead} 
              title="Mark all as read"
              className="p-1.5 rounded-lg text-zinc-500 hover:text-zinc-950 dark:hover:text-white hover:bg-zinc-200/60 dark:hover:bg-zinc-800 transition-colors"
            >
              <CheckCheck size={16} />
            </button>
          )}
          {notifications.length > 0 && (
            <button 
              onClick={clearAll} 
              title="Clear all"
              className="p-1.5 rounded-lg text-zinc-500 hover:text-zinc-950 dark:hover:text-white hover:bg-zinc-200/60 dark:hover:bg-zinc-800 transition-colors"
            >
              <Trash2 size={15} />
            </button>
          )}
          <button 
            onClick={onClose} 
            className="p-1.5 rounded-lg text-zinc-400 hover:text-zinc-950 dark:hover:text-white hover:bg-zinc-200/60 dark:hover:bg-zinc-800 transition-colors"
          >
            <X size={16} />
          </button>
        </div>
      </div>

      {/* Filter Tabs */}
      <div className="flex px-3 pt-2 pb-1 border-b border-zinc-100 dark:border-zinc-800/60 bg-zinc-50/50 dark:bg-zinc-900/50 gap-1 text-xs">
        <button 
          onClick={() => setFilter('all')} 
          className={`px-3 py-1.5 rounded-lg font-medium transition-all ${filter === 'all' ? 'bg-zinc-900 text-white dark:bg-white dark:text-zinc-950 font-semibold shadow-sm' : 'text-zinc-500 dark:text-zinc-400 hover:text-zinc-900 dark:hover:text-white'}`}
        >
          All ({notifications.length})
        </button>
        <button 
          onClick={() => setFilter('unread')} 
          className={`px-3 py-1.5 rounded-lg font-medium transition-all ${filter === 'unread' ? 'bg-zinc-900 text-white dark:bg-white dark:text-zinc-950 font-semibold shadow-sm' : 'text-zinc-500 dark:text-zinc-400 hover:text-zinc-900 dark:hover:text-white'}`}
        >
          Unread ({unreadCount})
        </button>
        <button 
          onClick={() => setFilter('alerts')} 
          className={`px-3 py-1.5 rounded-lg font-medium transition-all ${filter === 'alerts' ? 'bg-zinc-900 text-white dark:bg-white dark:text-zinc-950 font-semibold shadow-sm' : 'text-zinc-500 dark:text-zinc-400 hover:text-zinc-900 dark:hover:text-white'}`}
        >
          System Alerts
        </button>
      </div>

      {/* Notifications List */}
      <div className="overflow-y-auto divide-y divide-zinc-100 dark:divide-zinc-800/50 max-h-96">
        {filteredNotifications.length === 0 ? (
          <div className="py-12 px-6 text-center text-zinc-400 flex flex-col items-center">
            <Bell size={28} className="mb-2 opacity-30" />
            <p className="text-sm font-medium text-zinc-600 dark:text-zinc-300">All caught up!</p>
            <p className="text-xs text-zinc-400 mt-1">No new notifications in this category.</p>
          </div>
        ) : (
          filteredNotifications.map((n) => (
            <div
              key={n.id}
              onClick={() => handleNotificationClick(n)}
              className={`p-3.5 flex gap-3 items-start transition-colors cursor-pointer group ${
                !n.is_read 
                  ? 'bg-zinc-50/80 dark:bg-zinc-800/40 hover:bg-zinc-100/90 dark:hover:bg-zinc-800/70' 
                  : 'hover:bg-zinc-50 dark:hover:bg-zinc-850/50'
              }`}
            >
              {/* Type Icon Badge */}
              <div className="w-8 h-8 rounded-lg bg-zinc-100 dark:bg-zinc-800 border border-zinc-200 dark:border-zinc-700 flex items-center justify-center shrink-0 mt-0.5">
                {getIcon(n.category)}
              </div>

              {/* Content */}
              <div className="flex-1 min-w-0">
                <div className="flex items-center justify-between gap-1 mb-1">
                  <h3 className={`text-xs font-semibold truncate ${!n.is_read ? 'text-zinc-900 dark:text-white' : 'text-zinc-700 dark:text-zinc-300'}`}>
                    {n.title}
                  </h3>
                  <span className="text-[10px] text-zinc-400 shrink-0">{n.time}</span>
                </div>
                <p className="text-xs text-zinc-500 dark:text-zinc-400 line-clamp-2 leading-relaxed">
                  {n.body}
                </p>
                {n.link && (
                  <span className="inline-flex items-center gap-1 text-[11px] font-semibold text-zinc-900 dark:text-white mt-1.5 opacity-80 group-hover:opacity-100">
                    Open section <ExternalLink size={10} />
                  </span>
                )}
              </div>

              {/* Status / Dismiss */}
              <div className="flex flex-col items-end gap-2 shrink-0">
                {!n.is_read && (
                  <span className="w-2 h-2 rounded-full bg-zinc-900 dark:bg-white" />
                )}
                <button
                  onClick={(e) => {
                    e.stopPropagation()
                    deleteNotification(n.id)
                  }}
                  className="opacity-0 group-hover:opacity-100 p-1 text-zinc-400 hover:text-zinc-800 dark:hover:text-white transition-opacity"
                  title="Dismiss"
                >
                  <X size={12} />
                </button>
              </div>
            </div>
          ))
        )}
      </div>

      {/* Footer Actions: Full Page & Broadcast */}
      <div className="p-3 border-t border-zinc-200 dark:border-zinc-800 bg-zinc-50/90 dark:bg-zinc-950/60 flex flex-col gap-2">
        <button
          onClick={() => {
            navigate('/notifications')
            onClose()
          }}
          className="w-full flex items-center justify-center gap-2 py-2 px-3 rounded-xl bg-zinc-900 hover:bg-black text-white dark:bg-white dark:hover:bg-zinc-200 dark:text-zinc-950 text-xs font-semibold transition-all shadow-sm"
        >
          <ExternalLink size={13} />
          <span>Open Full Notification Page</span>
        </button>

        <button
          onClick={() => {
            navigate('/notifications')
            onClose()
          }}
          className="w-full flex items-center justify-center gap-2 py-1.5 px-3 rounded-xl border border-zinc-200 dark:border-surface-700 hover:bg-zinc-100 dark:hover:bg-surface-800 text-zinc-700 dark:text-surface-300 text-xs font-medium transition-all"
        >
          <Send size={12} />
          <span>Broadcast Push to Mobile App</span>
        </button>
      </div>
    </div>
  )
}
