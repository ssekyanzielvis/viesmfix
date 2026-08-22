import React, { useState } from 'react'
import { ToggleLeft, ShieldAlert, CreditCard, MessageCircle, Star, Download, Radio, BrainCircuit, Users } from 'lucide-react'

export default function Flags() {
  const [flags, setFlags] = useState({
    subscriptions_enabled: true,
    comments_enabled: true,
    ratings_enabled: true,
    downloads_enabled: true,
    live_sports_enabled: true,
    live_news_enabled: true,
    ai_recommendations_enabled: true,
    watch_parties_enabled: false,
    maintenance_mode: false,
  })

  const toggleFlag = (key: keyof typeof flags) => {
    // In a real app, this would dispatch a PUT to /api/v1/admin/settings
    setFlags(prev => ({ ...prev, [key]: !prev[key] }))
  }

  const features = [
    { key: 'subscriptions_enabled', title: 'Subscriptions System', icon: CreditCard, desc: 'Controls access to the paywall and premium tiers.' },
    { key: 'comments_enabled', title: 'Global Comments', icon: MessageCircle, desc: 'Enable or disable the commenting engine on all videos.' },
    { key: 'ratings_enabled', title: 'User Ratings', icon: Star, desc: 'Allow users to rate 1-5 stars on content.' },
    { key: 'downloads_enabled', title: 'Offline Downloads', icon: Download, desc: 'Allow premium users to download content.' },
    { key: 'live_sports_enabled', title: 'Live Sports Hub', icon: Radio, desc: 'Display the Live Sports navigation tab.' },
    { key: 'live_news_enabled', title: 'Live News Hub', icon: Radio, desc: 'Display the Live News navigation tab.' },
    { key: 'ai_recommendations_enabled', title: 'AI Recommendations', icon: BrainCircuit, desc: 'Use Gemini to construct the personalized homepage.' },
    { key: 'watch_parties_enabled', title: 'Watch Parties (Beta)', icon: Users, desc: 'Allow users to generate shareable sync links.' },
  ]

  return (
    <div className="space-y-6 animate-in">
      <div className="flex items-center justify-between border-b border-surface-800 pb-4">
        <h2 className="text-2xl font-bold text-white flex items-center gap-2">
          <ToggleLeft className="text-brand-400" /> Feature Flags
        </h2>
        
        <div className="flex items-center gap-3 bg-red-500/10 border border-red-500/30 px-4 py-2 rounded-lg">
          <ShieldAlert className="text-red-400" size={20} />
          <span className="text-white font-medium">Maintenance Mode</span>
          <button 
            onClick={() => toggleFlag('maintenance_mode')}
            className={`ml-4 w-12 h-6 rounded-full transition-colors relative flex items-center ${flags.maintenance_mode ? 'bg-red-500' : 'bg-surface-700'}`}
          >
            <div className={`w-4 h-4 rounded-full bg-white absolute transition-transform ${flags.maintenance_mode ? 'translate-x-7' : 'translate-x-1'}`} />
          </button>
        </div>
      </div>

      <div className="grid grid-cols-1 md:grid-cols-2 gap-6">
        {features.map((feature) => {
          const isActive = flags[feature.key as keyof typeof flags]
          return (
            <div key={feature.key} className="card p-6 border border-surface-800 hover:border-surface-600 transition-colors flex items-start gap-4">
              <div className={`w-12 h-12 rounded-lg flex items-center justify-center flex-shrink-0 ${isActive ? 'bg-brand-500/10 text-brand-400' : 'bg-surface-800 text-surface-500'}`}>
                <feature.icon size={24} />
              </div>
              <div className="flex-1">
                <h3 className="text-lg font-bold text-white mb-1">{feature.title}</h3>
                <p className="text-sm text-surface-400 mb-4">{feature.desc}</p>
                <div className="flex items-center gap-2">
                  <button 
                    onClick={() => toggleFlag(feature.key as keyof typeof flags)}
                    className={`w-12 h-6 rounded-full transition-colors relative flex items-center ${isActive ? 'bg-emerald-500' : 'bg-surface-700'}`}
                  >
                    <div className={`w-4 h-4 rounded-full bg-white absolute transition-transform ${isActive ? 'translate-x-7' : 'translate-x-1'}`} />
                  </button>
                  <span className={`text-xs font-medium uppercase tracking-wider ${isActive ? 'text-emerald-400' : 'text-surface-500'}`}>
                    {isActive ? 'Enabled' : 'Disabled'}
                  </span>
                </div>
              </div>
            </div>
          )
        })}
      </div>
    </div>
  )
}
