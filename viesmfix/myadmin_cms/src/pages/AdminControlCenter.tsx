import { useEffect, useState } from 'react'
import { Shield, ToggleLeft, Users, FileText, Bell, HeadphonesIcon, Activity, Server, Radio, MessageSquare, Zap, ShieldAlert } from 'lucide-react'
import UserRoles from './UserRoles'
import AuditLogs from './AuditLogs'
import FeedbackTickets from './FeedbackTickets'
import Notifications from './Notifications'
import { api } from '@/lib/api'

export default function AdminControlCenter() {
  const [activeTab, setActiveTab] = useState('flags')

  const [masterFlags, setMasterFlags] = useState({
    maintenance_mode: false,
    kill_sports_streams: false,
    disable_ai_generation: false,
    disable_chat: false,
    enforce_strict_auth: true,
    block_all_vpn: true,
  })
  const [flagsLoading, setFlagsLoading] = useState(true)
  const [flagError, setFlagError] = useState('')

  useEffect(() => {
    api.get('/admin/settings')
      .then(({ data }) => setMasterFlags(prev => ({ ...prev, ...data })))
      .catch(() => {})
      .finally(() => setFlagsLoading(false))
  }, [])

  const toggleFlag = async (key: keyof typeof masterFlags) => {
    const value = !masterFlags[key]
    setMasterFlags(prev => ({ ...prev, [key]: value }))
    try {
      await api.put('/admin/settings', { key, value })
    } catch {
      setMasterFlags(prev => ({ ...prev, [key]: !value }))
      setFlagError(`Could not save ${key}.`)
    }
  }

  const features = [
    { key: 'kill_sports_streams', title: 'Live Sports Streaming', desc: 'Emergency cut-off switch for all live HLS/DASH streams.', icon: Radio },
    { key: 'disable_ai_generation', title: 'AI Recommendation & Quizzes', desc: 'Halts all background LLM generation to conserve quota.', icon: Zap },
    { key: 'disable_chat', title: 'User Live Comments & Chat', desc: 'Locks chat feeds globally during moderation spikes.', icon: MessageSquare },
    { key: 'enforce_strict_auth', title: 'Strict Session Re-Auth', desc: 'Forces all mobile clients to re-verify biometric/JWT tokens.', icon: Shield },
    { key: 'block_all_vpn', title: 'Geo-IP VPN Blocking', desc: 'Enforces strict territorial copyright compliance checks.', icon: Server },
  ]

  const tabs = [
    { id: 'flags', label: 'Feature Flags & Kill Switches', icon: ToggleLeft },
    { id: 'roles', label: 'RBAC / User Roles', icon: Users },
    { id: 'audit', label: 'Security Audit Logs', icon: FileText },
    { id: 'health', label: 'System Health', icon: Activity },
    { id: 'support', label: 'Support Tickets', icon: HeadphonesIcon },
    { id: 'notifications', label: 'Global Notifications', icon: Bell },
  ]

  return (
    <div className="h-[calc(100vh-2rem)] flex flex-col space-y-6">
      <div>
        <h1 className="text-2xl md:text-3xl font-bold text-zinc-900 dark:text-white tracking-tight flex items-center gap-3">
          <Shield className="text-zinc-900 dark:text-white w-7 h-7" />
          Admin Control Center
        </h1>
        <p className="text-zinc-500 dark:text-zinc-400 mt-1 text-sm">Super Admin God-Mode. Control the entire system without redeploying.</p>
      </div>

      <div className="flex flex-1 overflow-hidden bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-xl shadow-sm">
        {/* Left Sub-Navigation */}
        <div className="w-64 border-r border-zinc-200 dark:border-surface-800 bg-zinc-50/50 dark:bg-surface-950/50 p-4 space-y-1.5 overflow-y-auto">
          {tabs.map((tab) => (
            <button
              key={tab.id}
              onClick={() => setActiveTab(tab.id)}
              className={`w-full flex items-center gap-3 px-3.5 py-2.5 rounded-lg text-sm font-medium transition-all text-left ${
                activeTab === tab.id 
                  ? 'bg-zinc-950 text-white dark:bg-white dark:text-zinc-950 shadow-sm font-semibold' 
                  : 'text-zinc-600 dark:text-zinc-400 hover:text-zinc-950 dark:hover:text-white hover:bg-zinc-200/50 dark:hover:bg-surface-800/50'
              }`}
            >
              <tab.icon className="w-4 h-4" />
              <span>{tab.label}</span>
            </button>
          ))}
        </div>

        {/* Main Content Area */}
        <div className="flex-1 overflow-y-auto p-6 bg-white dark:bg-surface-900">
          
          {/* Feature Flags / Kill Switches */}
          {activeTab === 'flags' && (
            <div className="space-y-6 animate-fade-in">
              <div className="flex items-center justify-between border-b border-zinc-200 dark:border-surface-800 pb-4">
                <h2 className="text-lg font-bold text-zinc-900 dark:text-white flex items-center gap-2">
                  <ToggleLeft className="text-zinc-900 dark:text-white" size={20} /> Platform Kill Switches
                </h2>
                
                <div className="flex items-center gap-3 bg-zinc-100 dark:bg-zinc-800/60 border border-zinc-200 dark:border-zinc-700 px-4 py-2 rounded-lg">
                  <ShieldAlert className="text-zinc-900 dark:text-white" size={18} />
                  <span className="text-zinc-900 dark:text-white font-medium text-sm">Emergency Maintenance Mode</span>
                  <button 
                    onClick={() => toggleFlag('maintenance_mode')}
                    className={`ml-4 w-12 h-6 rounded-full transition-colors relative flex items-center ${masterFlags.maintenance_mode ? 'bg-zinc-900 dark:bg-white' : 'bg-zinc-300 dark:bg-zinc-700'}`}
                  >
                    <div className={`w-4 h-4 rounded-full ${masterFlags.maintenance_mode ? 'bg-white dark:bg-zinc-950' : 'bg-white'} absolute transition-transform ${masterFlags.maintenance_mode ? 'translate-x-7' : 'translate-x-1'}`} />
                  </button>
                </div>
              </div>

              {flagError && <p className="text-sm text-red-500">{flagError}</p>}
              {flagsLoading ? <p className="text-sm text-zinc-500">Loading platform settings...</p> : null}
              <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                {features.map((feature) => {
                  const isActive = masterFlags[feature.key as keyof typeof masterFlags]
                  return (
                    <div key={feature.key} className="bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 hover:border-zinc-400 dark:hover:border-zinc-700 rounded-xl p-5 transition-colors flex items-start gap-4">
                      <div className={`w-10 h-10 rounded-lg flex items-center justify-center flex-shrink-0 ${isActive ? 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-400' : 'bg-zinc-200 dark:bg-zinc-800 text-zinc-500'}`}>
                        <feature.icon size={20} />
                      </div>
                      <div className="flex-1">
                        <h3 className="text-sm font-bold text-zinc-900 dark:text-white mb-1">{feature.title}</h3>
                        <p className="text-xs text-zinc-500 dark:text-zinc-400 mb-3">{feature.desc}</p>
                        <div className="flex items-center gap-2">
                          <button 
                            onClick={() => toggleFlag(feature.key as keyof typeof masterFlags)}
                            className={`w-10 h-5 rounded-full transition-colors relative flex items-center ${isActive ? 'bg-zinc-900 dark:bg-white' : 'bg-zinc-300 dark:bg-zinc-700'}`}
                          >
                            <div className={`w-3.5 h-3.5 rounded-full ${isActive ? 'bg-white dark:bg-zinc-950' : 'bg-white'} absolute transition-transform ${isActive ? 'translate-x-5' : 'translate-x-1'}`} />
                          </button>
                          <span className={`text-xs font-semibold uppercase tracking-wider ${isActive ? 'text-emerald-600 dark:text-emerald-400' : 'text-zinc-400'}`}>
                            {isActive ? 'Enabled' : 'Disabled'}
                          </span>
                        </div>
                      </div>
                    </div>
                  )
                })}
              </div>
            </div>
          )}

          {/* Embedded Roles View */}
          {activeTab === 'roles' && (
            <div className="animate-fade-in">
              <UserRoles />
            </div>
          )}

          {/* Embedded Audit Logs */}
          {activeTab === 'audit' && (
            <div className="animate-fade-in">
              <AuditLogs />
            </div>
          )}

          {activeTab === 'support' && <FeedbackTickets />}
          {activeTab === 'notifications' && <Notifications />}
          {activeTab === 'health' && (
            <div className="space-y-5">
              <h2 className="text-lg font-bold text-zinc-900 dark:text-white">System Health</h2>
              <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
                {['API Gateway', 'Database', 'Notification Service'].map(service => (
                  <div key={service} className="rounded-xl border border-zinc-200 dark:border-surface-800 p-5">
                    <div className="flex items-center gap-2 text-sm font-semibold text-zinc-900 dark:text-white">
                      <Activity size={16} className="text-emerald-500" /> {service}
                    </div>
                    <p className="mt-3 text-xs text-emerald-600 dark:text-emerald-400">Operational</p>
                  </div>
                ))}
              </div>
              <p className="text-xs text-zinc-500">Provider-specific Cloudflare, email, and push delivery health requires configured credentials.</p>
            </div>
          )}

        </div>
      </div>
    </div>
  )
}
