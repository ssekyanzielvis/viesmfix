import React from 'react'
import { NavLink } from 'react-router-dom'
import { 
  LayoutDashboard, Film, Tv, Compass, PlusCircle, Radio, Users, UserPlus, MessageCircle, Star, Bell, Shield, Sparkles, ClipboardList, LogOut, Trophy, Gamepad2, Dna, Folder, Globe, HeadphonesIcon, CreditCard
} from 'lucide-react'
import { useNotifications } from '@/lib/NotificationContext'

const links = [
  { to: '/',                 icon: LayoutDashboard, label: 'Dashboard'        },
  { to: '/catalog',          icon: Film,            label: 'Content & Catalog' },
  { to: '/series',           icon: Tv,              label: 'Series & Episodes' },
  { to: '/discovery',        icon: Compass,         label: 'Discovery & Availability' },
  { to: '/internet-archive', icon: Globe,           label: 'Internet Archive' },
  { to: '/content/create',   icon: PlusCircle,      label: 'Add Content'      },
  { to: '/categories',    icon: Folder,          label: 'Categories'      },
  { to: '/live',          icon: Radio,           label: 'Live'            },
  { to: '/users',         icon: Users,           label: 'Users'           },
  { to: '/users/create',  icon: UserPlus,        label: 'Create User'     },
  { to: '/subscriptions', icon: CreditCard,      label: 'Subscriptions & Billing' },
  { to: '/sports',        icon: Trophy,          label: 'Sports CMS'      },
  { to: '/comments',      icon: MessageCircle,   label: 'Comments'        },
  { to: '/ratings',       icon: Star,            label: 'Ratings'         },
  { to: '/feedback',      icon: HeadphonesIcon,  label: 'Feedback & Support' },
  { to: '/notifications', icon: Bell,            label: 'Notifications'   },
  { to: '/admin',         icon: Shield,          label: 'Admin Control Center' },
  { to: '/gamification',  icon: Gamepad2,        label: 'Gamification'    },
  { to: '/dna',           icon: Dna,             label: 'Movie DNA'       },
  { to: '/ai',            icon: Sparkles,        label: 'AI Services'     },
  { to: '/reports',       icon: ClipboardList,   label: 'Reports'         },
]

export function Sidebar({ isOpen = true }: { isOpen?: boolean }) {
  const { unreadCount } = useNotifications()

  return (
    <aside className={`fixed inset-y-0 left-0 z-30 bg-white dark:bg-surface-950 border-r border-zinc-200 dark:border-surface-800/60 flex flex-col transition-all duration-300 ${isOpen ? 'w-60' : 'w-16'}`}>
      {/* Logo */}
      <div className={`h-16 flex items-center ${isOpen ? 'px-5 gap-3' : 'justify-center'} border-b border-zinc-200 dark:border-surface-800/60`}>
        <div className="w-8 h-8 rounded-lg bg-zinc-900 text-white dark:bg-white dark:text-zinc-950 flex items-center justify-center shrink-0 font-bold shadow-sm">
          <Film size={16} />
        </div>
        {isOpen && (
          <span className="font-bold text-lg tracking-tight text-zinc-900 dark:text-surface-50 whitespace-nowrap overflow-hidden">
            ViesMFix <span className="text-zinc-500 dark:text-zinc-400 text-xs font-semibold uppercase tracking-wider">CMS</span>
          </span>
        )}
      </div>

      {/* Navigation */}
      <nav className={`flex-1 overflow-y-auto ${isOpen ? 'px-3' : 'px-2'} py-4 space-y-1`}>
        {links.map(({ to, icon: Icon, label }) => {
          const isNotif = to === '/notifications' && unreadCount > 0
          return (
            <NavLink
              key={to}
              to={to}
              end={to === '/'}
              className={({ isActive }) => `nav-item relative ${isActive ? 'active' : ''} ${!isOpen ? 'justify-center px-0' : ''}`}
              title={!isOpen ? label : undefined}
            >
              <div className="relative shrink-0">
                <Icon size={16} />
                {!isOpen && isNotif && (
                  <span className="absolute -top-1 -right-1 w-2 h-2 rounded-full bg-zinc-900 dark:bg-white animate-pulse" />
                )}
              </div>
              {isOpen && <span className="whitespace-nowrap overflow-hidden flex-1">{label}</span>}
              {isOpen && isNotif && (
                <span className="text-[10px] font-bold px-1.5 py-0.5 rounded-full bg-zinc-900 text-white dark:bg-white dark:text-zinc-950 ml-auto">
                  {unreadCount}
                </span>
              )}
            </NavLink>
          )
        })}
      </nav>

      {/* Sign out */}
      <div className={`pb-4 ${isOpen ? 'px-3' : 'px-2'}`}>
        <div className="glow-divider" />
        <button
          className={`nav-item w-full text-zinc-600 dark:text-zinc-400 hover:text-zinc-950 dark:hover:text-white hover:bg-zinc-100 dark:hover:bg-zinc-800 ${!isOpen ? 'justify-center px-0' : ''}`}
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
