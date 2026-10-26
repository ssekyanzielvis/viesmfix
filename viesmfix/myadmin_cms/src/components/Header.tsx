import { useState } from 'react'
import { Bell, Search, Shield, LogOut, Menu, Sun, Moon } from 'lucide-react'
import { useAuth } from '@/lib/AuthContext'
import { useTheme } from '@/lib/ThemeContext'
import { useNotifications } from '@/lib/NotificationContext'
import { NotificationCenter } from './NotificationCenter'

interface Props { 
  title: string
  toggleSidebar?: () => void 
}

export function Header({ title, toggleSidebar }: Props) {
  const { signOut } = useAuth()
  const { theme, toggleTheme } = useTheme()
  const { unreadCount } = useNotifications()
  const [notificationsOpen, setNotificationsOpen] = useState(false)

  return (
    <header className="h-16 flex items-center justify-between px-6 border-b border-zinc-200 dark:border-surface-800/60 bg-white/80 dark:bg-surface-950/80 backdrop-blur-sm transition-colors duration-200 relative z-30">
      <div className="flex items-center gap-4">
        {toggleSidebar && (
          <button 
            onClick={toggleSidebar} 
            className="p-2 -ml-2 rounded-lg hover:bg-zinc-100 dark:hover:bg-surface-800/60 text-zinc-500 dark:text-surface-400 hover:text-zinc-950 dark:hover:text-surface-100 transition-colors"
            title="Toggle Sidebar"
          >
            <Menu size={20} />
          </button>
        )}
        <h1 className="text-lg font-semibold text-zinc-900 dark:text-surface-50">{title}</h1>
      </div>

      <div className="flex items-center gap-3">
        {/* Search */}
        <div className="relative hidden md:block">
          <Search size={14} className="absolute left-3 top-1/2 -translate-y-1/2 text-zinc-400 dark:text-surface-500" />
          <input
            className="input-field w-56 pl-9 py-1.5 text-xs"
            placeholder="Search catalog, users…"
          />
        </div>

        {/* Theme Toggle (Dark / Light) */}
        <button
          onClick={toggleTheme}
          title={theme === 'dark' ? 'Switch to Light mode' : 'Switch to Dark mode'}
          className="p-2 rounded-lg hover:bg-zinc-100 dark:hover:bg-surface-800/60 text-zinc-600 dark:text-surface-300 hover:text-zinc-950 dark:hover:text-white transition-colors"
        >
          {theme === 'dark' ? (
            <Sun size={17} className="text-amber-400" />
          ) : (
            <Moon size={17} className="text-zinc-700" />
          )}
        </button>

        {/* Notifications Popover Trigger */}
        <div className="relative">
          <button 
            onClick={() => setNotificationsOpen(prev => !prev)}
            title="Notification Center"
            className={`relative p-2 rounded-lg transition-all ${
              notificationsOpen 
                ? 'bg-zinc-200 dark:bg-surface-800 text-zinc-950 dark:text-white shadow-inner' 
                : 'hover:bg-zinc-100 dark:hover:bg-surface-800/60 text-zinc-600 dark:text-surface-400 hover:text-zinc-950 dark:hover:text-surface-100'
            }`}
          >
            <Bell size={17} />
            {unreadCount > 0 && (
              <span className="absolute top-1.5 right-1.5 w-2 h-2 bg-zinc-900 dark:bg-white rounded-full ring-2 ring-white dark:ring-surface-950 animate-pulse" />
            )}
          </button>

          {/* Floating Dropdown Center */}
          <NotificationCenter 
            isOpen={notificationsOpen} 
            onClose={() => setNotificationsOpen(false)} 
          />
        </div>

        {/* Admin badge */}
        <div className="flex items-center gap-2 px-3 py-1.5 rounded-lg bg-zinc-100 dark:bg-white/10 border border-zinc-200 dark:border-white/15">
          <Shield size={13} className="text-zinc-700 dark:text-zinc-200" />
          <span className="text-xs font-semibold text-zinc-800 dark:text-zinc-200">Super Admin</span>
        </div>

        {/* Logout */}
        <button 
          onClick={signOut}
          title="Sign out"
          className="p-2 ml-1 rounded-lg hover:bg-zinc-100 dark:hover:bg-surface-800/60 text-zinc-500 dark:text-surface-400 hover:text-zinc-950 dark:hover:text-white transition-colors"
        >
          <LogOut size={16} />
        </button>
      </div>
    </header>
  )
}
