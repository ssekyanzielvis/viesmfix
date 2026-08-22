import React from 'react'
import { NavLink } from 'react-router-dom'
import { 
  LayoutDashboard, Film, Radio, Users, MessageCircle, Star, Bell, Shield, Sparkles, ClipboardList, LogOut, Trophy, Gamepad2, Dna, Folder
} from 'lucide-react'

const links = [
  { to: '/',              icon: LayoutDashboard, label: 'Dashboard'       },
  { to: '/catalog',       icon: Film,            label: 'Content & Catalog' },
  { to: '/categories',    icon: Folder,          label: 'Categories'      },
  { to: '/live',          icon: Radio,           label: 'Live'            },
  { to: '/users',         icon: Users,           label: 'Users'           },
  { to: '/sports',        icon: Trophy,          label: 'Sports CMS'      },
  { to: '/comments',      icon: MessageCircle,   label: 'Comments'        },
  { to: '/ratings',       icon: Star,            label: 'Ratings'         },
  { to: '/notifications', icon: Bell,            label: 'Notifications'   },
  { to: '/admin',         icon: Shield,          label: 'Admin Control Center' },
  { to: '/gamification',  icon: Gamepad2,        label: 'Gamification'    },
  { to: '/dna',           icon: Dna,             label: 'Movie DNA'       },
  { to: '/ai',            icon: Sparkles,        label: 'AI Services'     },
  { to: '/reports',       icon: ClipboardList,   label: 'Reports'         },
  { to: '/feedback',      icon: MessageCircle,   label: 'Support Tickets' },
]

export function Sidebar({ isOpen = true }: { isOpen?: boolean }) {
  return (
    <aside className={`fixed inset-y-0 left-0 z-30 bg-surface-950 border-r border-surface-800/60 flex flex-col transition-all duration-300 ${isOpen ? 'w-60' : 'w-16'}`}>
      {/* Logo */}
      <div className={`h-16 flex items-center ${isOpen ? 'px-5 gap-3' : 'justify-center'} border-b border-surface-800/60`}>
        <div className="w-8 h-8 rounded-lg bg-gradient-to-br from-brand-500 to-brand-700 flex items-center justify-center shadow-glow shrink-0">
          <Film size={16} className="text-white" />
        </div>
        {isOpen && (
          <span className="font-bold text-lg tracking-tight text-surface-50 whitespace-nowrap overflow-hidden">
            ViesMFix <span className="text-brand-400 text-xs font-semibold">CMS</span>
          </span>
        )}
      </div>

      {/* Navigation */}
      <nav className={`flex-1 overflow-y-auto ${isOpen ? 'px-3' : 'px-2'} py-4 space-y-0.5`}>
        {links.map(({ to, icon: Icon, label }) => (
          <NavLink
            key={to}
            to={to}
            end={to === '/'}
            className={({ isActive }) => `nav-item ${isActive ? 'active' : ''} ${!isOpen && 'justify-center px-0'}`}
            title={!isOpen ? label : undefined}
          >
            <Icon size={16} className="shrink-0" />
            {isOpen && <span className="whitespace-nowrap overflow-hidden">{label}</span>}
          </NavLink>
        ))}
      </nav>

      {/* Sign out */}
      <div className={`pb-4 ${isOpen ? 'px-3' : 'px-2'}`}>
        <div className="glow-divider" />
        <button
          className={`nav-item w-full text-red-400 hover:text-red-300 hover:bg-red-500/10 ${!isOpen && 'justify-center px-0'}`}
          onClick={() => {
            sessionStorage.clear()
            window.location.href = '/login'
          }}
          title={!isOpen ? "Sign Out" : undefined}
        >
          <LogOut size={16} className="shrink-0" />
          {isOpen && <span className="whitespace-nowrap overflow-hidden">Sign Out</span>}
        </button>
      </div>
    </aside>
  )
}
