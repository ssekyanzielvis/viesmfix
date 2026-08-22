import React, { useState } from 'react'
import { Radio, Plus, Users, Settings } from 'lucide-react'

export default function Live() {
  const [activeTab, setActiveTab] = useState<'Sports' | 'News' | 'TV' | 'Events'>('Sports')

  const tabs = ['Sports', 'News', 'TV', 'Events']

  const streams = [
    { id: 1, title: 'Champions League Final', category: 'Sports', viewers: '4.2M', status: 'Live', uptime: '02:14:30' },
    { id: 2, title: 'Formula 1 Grand Prix', category: 'Sports', viewers: '850K', status: 'Scheduled', uptime: '--:--:--' },
    { id: 3, title: 'Breaking News: Election', category: 'News', viewers: '1.1M', status: 'Live', uptime: '05:22:10' },
    { id: 4, title: 'Comedy Central 24/7', category: 'TV', viewers: '45K', status: 'Live', uptime: '99:99:99' },
    { id: 5, title: 'Tech Keynote 2026', category: 'Events', viewers: '320K', status: 'Live', uptime: '01:05:00' },
  ]

  const filtered = streams.filter(s => s.category === activeTab)

  return (
    <div className="space-y-6 animate-in">
      <div className="flex items-center justify-between border-b border-surface-800 pb-4">
        <div className="flex gap-6">
          {tabs.map(tab => (
            <button 
              key={tab}
              onClick={() => setActiveTab(tab as any)}
              className={`text-lg font-medium transition-colors ${activeTab === tab ? 'text-brand-400 border-b-2 border-brand-400 pb-4 -mb-4' : 'text-surface-400 hover:text-white'}`}
            >
              {tab}
            </button>
          ))}
        </div>
        <button className="btn-primary flex items-center gap-2">
          <Plus size={16} /> Create Stream
        </button>
      </div>

      <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-6">
        {filtered.map(stream => (
          <div key={stream.id} className="card p-6 border border-surface-800 hover:border-brand-500/50 transition-all flex flex-col">
            <div className="flex justify-between items-start mb-4">
              <div className="flex items-center gap-2">
                {stream.status === 'Live' ? (
                  <span className="flex items-center gap-1.5 text-xs font-bold text-red-500 bg-red-500/10 px-2 py-1 rounded">
                    <span className="w-1.5 h-1.5 rounded-full bg-red-500 animate-pulse" /> LIVE
                  </span>
                ) : (
                  <span className="text-xs font-bold text-blue-400 bg-blue-500/10 px-2 py-1 rounded">
                    SCHEDULED
                  </span>
                )}
              </div>
              <button className="text-surface-400 hover:text-white"><Settings size={18} /></button>
            </div>
            
            <h3 className="text-xl font-bold text-white mb-2 line-clamp-2">{stream.title}</h3>
            
            <div className="mt-auto pt-4 flex items-center justify-between border-t border-surface-800 text-sm">
              <div className="flex items-center gap-1.5 text-surface-300">
                <Users size={14} className="text-emerald-400" />
                {stream.viewers}
              </div>
              <div className="flex items-center gap-1.5 text-surface-300">
                <Radio size={14} className="text-brand-400" />
                {stream.uptime}
              </div>
            </div>
          </div>
        ))}
        {filtered.length === 0 && (
           <div className="col-span-full py-12 text-center text-surface-500">
             No streams in this category.
           </div>
        )}
      </div>
    </div>
  )
}
