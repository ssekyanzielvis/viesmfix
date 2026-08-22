import React from 'react'
import { Bell, Search, Shield, LogOut, Menu } from 'lucide-react'
import { useAuth } from '@/lib/AuthContext'

interface Props { title: string; toggleSidebar?: () => void }

export function Header({ title, toggleSidebar }: Props) {
  const { signOut } = useAuth()

  return (
    <header className="h-16 flex items-center justify-between px-6 border-b border-surface-800/60 bg-surface-950/80 backdrop-blur-sm">
      <div className="flex items-center gap-4">
        {toggleSidebar && (
          <button 
            onClick={toggleSidebar} 
            className="p-2 -ml-2 rounded-lg hover:bg-surface-800/60 text-surface-400 hover:text-surface-100 transition-colors"
          >
            <Menu size={20} />
          </button>
        )}
        <h1 className="text-lg font-semibold text-surface-50">{title}</h1>
      </div>

      <div className="flex items-center gap-3">
        {/* Search */}
        <div className="relative hidden md:block">
          <Search size={14} className="absolute left-3 top-1/2 -translate-y-1/2 text-surface-500" />
          <input
            className="input-field w-56 pl-9 py-1.5 text-xs"
            placeholder="Search catalog, users…"
          />
        </div>

        {/* Notifications */}
        <button className="relative p-2 rounded-lg hover:bg-surface-800/60 text-surface-400 hover:text-surface-100 transition-colors">
          <Bell size={16} />
          <span className="absolute top-1.5 right-1.5 w-1.5 h-1.5 bg-brand-500 rounded-full" />
        </button>

        {/* Admin badge */}
        <div className="flex items-center gap-2 px-3 py-1.5 rounded-lg bg-brand-500/10 border border-brand-500/20">
          <Shield size={13} className="text-brand-400" />
          <span className="text-xs font-semibold text-brand-300">Super Admin</span>
        </div>

        {/* Logout */}
        <button 
          onClick={signOut}
          title="Sign out"
          className="p-2 ml-2 rounded-lg hover:bg-rose-500/10 text-surface-400 hover:text-rose-400 transition-colors"
        >
          <LogOut size={16} />
        </button>
      </div>
    </header>
  )
}

