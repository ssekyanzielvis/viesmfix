import React, { createContext, useContext, useState, useEffect } from 'react'

export interface AdminNotification {
  id: string | number
  title: string
  body: string
  time: string
  category: 'system' | 'sports' | 'payment' | 'moderation' | 'content' | 'broadcast'
  severity?: 'critical' | 'warning' | 'info' | 'success'
  is_read: boolean
  link?: string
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

interface NotificationContextType {
  notifications: AdminNotification[]
  unreadCount: number
  markAsRead: (id: string | number) => void
  markAllAsRead: () => void
  deleteNotification: (id: string | number) => void
  clearAll: () => void
  addNotification: (item: Omit<AdminNotification, 'id'>) => void
  refreshNotifications: () => Promise<void>
}

const NotificationContext = createContext<NotificationContextType>({
  notifications: [],
  unreadCount: 0,
  markAsRead: () => {},
  markAllAsRead: () => {},
  deleteNotification: () => {},
  clearAll: () => {},
  addNotification: () => {},
  refreshNotifications: async () => {},
})

export const useNotifications = () => useContext(NotificationContext)

export const NotificationProvider = ({ children }: { children: React.ReactNode }) => {
  const [notifications, setNotifications] = useState<AdminNotification[]>(() => {
    try {
      const saved = localStorage.getItem('viesmfix_admin_inbox')
      return saved ? JSON.parse(saved) : INITIAL_INBOX
    } catch {
      return INITIAL_INBOX
    }
  })

  // Sync to localStorage
  useEffect(() => {
    localStorage.setItem('viesmfix_admin_inbox', JSON.stringify(notifications))
  }, [notifications])

  // Sync with backend API on mount
  const refreshNotifications = async () => {
    try {
      const res = await fetch('http://127.0.0.1:8000/api/v1/notifications/')
      if (res.ok) {
        const data = await res.json()
        if (Array.isArray(data) && data.length > 0) {
          setNotifications(prev => {
            const existingIds = new Set(prev.map(p => String(p.id)))
            const fresh: AdminNotification[] = data
              .filter(d => !existingIds.has(String(d.id)))
              .map(d => ({
                id: d.id,
                title: d.title,
                body: d.body,
                time: 'Recently',
                category: d.type === 'sports' ? 'sports' : d.type === 'new_movie' ? 'content' : 'broadcast',
                severity: 'info',
                is_read: !!d.is_read,
                link: d.type === 'sports' ? '/sports' : '/catalog'
              }))
            return [...fresh, ...prev]
          })
        }
      }
    } catch {
      // Local fallback
    }
  }

  useEffect(() => {
    refreshNotifications()
  }, [])

  const unreadCount = notifications.filter(n => !n.is_read).length

  const markAsRead = (id: string | number) => {
    setNotifications(prev => prev.map(n => n.id === id ? { ...n, is_read: true } : n))
  }

  const markAllAsRead = () => {
    setNotifications(prev => prev.map(n => ({ ...n, is_read: true })))
  }

  const deleteNotification = (id: string | number) => {
    setNotifications(prev => prev.filter(n => n.id !== id))
  }

  const clearAll = () => {
    setNotifications([])
  }

  const addNotification = (item: Omit<AdminNotification, 'id'>) => {
    const newItem: AdminNotification = {
      ...item,
      id: Date.now()
    }
    setNotifications(prev => [newItem, ...prev])
  }

  return (
    <NotificationContext.Provider
      value={{
        notifications,
        unreadCount,
        markAsRead,
        markAllAsRead,
        deleteNotification,
        clearAll,
        addNotification,
        refreshNotifications,
      }}
    >
      {children}
    </NotificationContext.Provider>
  )
}
