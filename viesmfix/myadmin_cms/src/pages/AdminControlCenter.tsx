import { useState } from 'react'
import { Shield, ToggleLeft, Users, Activity, MessageSquare, Bell, ClipboardList, ShieldAlert, CreditCard, MessageCircle, DollarSign, Video, Radio, BrainCircuit, HeadphonesIcon } from 'lucide-react'
import Flags from './Flags'
import UserRoles from './UserRoles'
import AuditLogs from './AuditLogs'

export default function AdminControlCenter() {
  const [activeTab, setActiveTab] = useState('flags')

  // Super Admin exact feature flag state
  const [masterFlags, setMasterFlags] = useState({
    comments: true,
    chat: true,
    subscriptions: true,
    ads: true,
    streaming: true,
    news: true,
    ai: true,
    maintenance_mode: false,
  })

  const toggleFlag = (key: keyof typeof masterFlags) => {
    setMasterFlags(prev => ({ ...prev, [key]: !prev[key] }))
  }

  const features = [
    { key: 'comments', title: 'Global Comments', icon: MessageCircle, desc: 'Allow users to post comments on videos.' },
    { key: 'chat', title: 'Live Chat', icon: MessageSquare, desc: 'Enable chat during live sports events.' },
    { key: 'subscriptions', title: 'Subscriptions & Paywall', icon: CreditCard, desc: 'Controls access to premium content.' },
    { key: 'ads', title: 'Advertisements', icon: DollarSign, desc: 'Serve dynamic ad campaigns.' },
    { key: 'streaming', title: 'VOD & Live Streaming', icon: Video, desc: 'Enable video playback functionality globally.' },
    { key: 'news', title: 'Live News', icon: Radio, desc: 'Enable the Live News broadcast tab.' },
    { key: 'ai', title: 'AI Integration', icon: BrainCircuit, desc: 'Enable Gemini AI for recommendations and analytics.' },
  ]

  const tabs = [
    { id: 'flags', label: 'Feature Flags (Kill Switches)', icon: ToggleLeft },
    { id: 'roles', label: 'Roles & Permissions', icon: Users },
    { id: 'audit', label: 'Audit Logs', icon: ClipboardList },
    { id: 'health', label: 'System Health', icon: Activity },
    { id: 'support', label: 'Support Tickets', icon: HeadphonesIcon },
    { id: 'notifications', label: 'Global Notifications', icon: Bell },
  ]

  return (
    <div className="h-[calc(100vh-2rem)] flex flex-col space-y-6">
      <div>
        <h1 className="text-3xl font-bold text-white tracking-tight flex items-center gap-3">
          <Shield className="text-rose-500 w-8 h-8" />
          Admin Control Center
        </h1>
        <p className="text-zinc-400 mt-1">Super Admin God-Mode. Control the entire system without redeploying.</p>
      </div>

      <div className="flex flex-1 overflow-hidden bg-zinc-900 border border-zinc-800 rounded-xl">
        {/* Left Sub-Navigation */}
        <div className="w-64 border-r border-zinc-800 bg-zinc-950/50 p-4 space-y-2 overflow-y-auto">
          {tabs.map((tab) => (
            <button
              key={tab.id}
              onClick={() => setActiveTab(tab.id)}
              className={`w-full flex items-center gap-3 px-4 py-3 rounded-lg font-medium transition-colors text-left ${
                activeTab === tab.id 
                  ? 'bg-rose-500/10 text-rose-500 border border-rose-500/20' 
                  : 'text-zinc-400 hover:text-white hover:bg-zinc-800/50'
              }`}
            >
              <tab.icon className="w-5 h-5" />
              {tab.label}
            </button>
          ))}
        </div>

        {/* Main Content Area */}
        <div className="flex-1 overflow-y-auto p-6 bg-zinc-900">
          
          {/* Feature Flags / Kill Switches */}
          {activeTab === 'flags' && (
            <div className="space-y-6 animate-in">
              <div className="flex items-center justify-between border-b border-zinc-800 pb-4">
                <h2 className="text-2xl font-bold text-white flex items-center gap-2">
                  <ToggleLeft className="text-rose-500" /> Platform Kill Switches
                </h2>
                
                <div className="flex items-center gap-3 bg-red-500/10 border border-red-500/30 px-4 py-2 rounded-lg">
                  <ShieldAlert className="text-red-400" size={20} />
                  <span className="text-white font-medium">Emergency Maintenance Mode</span>
                  <button 
                    onClick={() => toggleFlag('maintenance_mode')}
                    className={`ml-4 w-12 h-6 rounded-full transition-colors relative flex items-center ${masterFlags.maintenance_mode ? 'bg-red-500' : 'bg-zinc-700'}`}
                  >
                    <div className={`w-4 h-4 rounded-full bg-white absolute transition-transform ${masterFlags.maintenance_mode ? 'translate-x-7' : 'translate-x-1'}`} />
                  </button>
                </div>
              </div>

              <div className="grid grid-cols-1 md:grid-cols-2 gap-6">
                {features.map((feature) => {
                  const isActive = masterFlags[feature.key as keyof typeof masterFlags]
                  return (
                    <div key={feature.key} className="bg-zinc-950/50 border border-zinc-800 hover:border-zinc-600 rounded-xl p-6 transition-colors flex items-start gap-4">
                      <div className={`w-12 h-12 rounded-lg flex items-center justify-center flex-shrink-0 ${isActive ? 'bg-emerald-500/10 text-emerald-400' : 'bg-red-500/10 text-red-400'}`}>
                        <feature.icon size={24} />
                      </div>
                      <div className="flex-1">
                        <h3 className="text-lg font-bold text-white mb-1">{feature.title}</h3>
                        <p className="text-sm text-zinc-400 mb-4">{feature.desc}</p>
                        <div className="flex items-center gap-2">
                          <button 
                            onClick={() => toggleFlag(feature.key as keyof typeof masterFlags)}
                            className={`w-12 h-6 rounded-full transition-colors relative flex items-center ${isActive ? 'bg-emerald-500' : 'bg-zinc-700'}`}
                          >
                            <div className={`w-4 h-4 rounded-full bg-white absolute transition-transform ${isActive ? 'translate-x-7' : 'translate-x-1'}`} />
                          </button>
                          <span className={`text-xs font-medium uppercase tracking-wider ${isActive ? 'text-emerald-400' : 'text-zinc-500'}`}>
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
            <div className="animate-in">
              <UserRoles />
            </div>
          )}

          {/* Embedded Audit Logs */}
          {activeTab === 'audit' && (
            <div className="animate-in">
              <AuditLogs />
            </div>
          )}

          {/* Placeholders for other tabs */}
          {['health', 'support', 'notifications'].includes(activeTab) && (
            <div className="flex flex-col items-center justify-center h-full text-zinc-500 space-y-4">
              <Activity className="w-16 h-16 text-zinc-700" />
              <h2 className="text-xl font-medium text-white">Module Initializing...</h2>
              <p>This section is securely connected to the backend telemetry streams.</p>
            </div>
          )}

        </div>
      </div>
    </div>
  )
}
