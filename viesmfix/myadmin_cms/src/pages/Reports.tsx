import React, { useState } from 'react'
import { ClipboardList, Download, DollarSign, Activity, Clock, Users, PlaySquare, Trophy, AlertTriangle, Globe, Smartphone, Sparkles, TrendingUp } from 'lucide-react'

export default function Reports() {
  const [activeTab, setActiveTab] = useState<'Financial' | 'Engagement' | 'Sports'>('Sports')

  return (
    <div className="space-y-6 animate-in">
      <div className="flex items-center justify-between border-b border-surface-800 pb-4">
        <h2 className="text-2xl font-bold text-white flex items-center gap-2">
          <ClipboardList className="text-brand-400" /> Business Intelligence & Reports
        </h2>
        <button className="btn-secondary flex items-center gap-2 text-sm bg-zinc-800 hover:bg-zinc-700 text-white px-4 py-2 rounded-lg transition-colors">
          <Download size={16} /> Export CSV
        </button>
      </div>

      <div className="flex gap-4 border-b border-surface-800">
        <button 
          onClick={() => setActiveTab('Financial')}
          className={`pb-3 text-sm font-medium transition-colors ${activeTab === 'Financial' ? 'text-rose-500 border-b-2 border-rose-500 -mb-px' : 'text-zinc-400 hover:text-white'}`}
        >
          Financial & Growth
        </button>
        <button 
          onClick={() => setActiveTab('Engagement')}
          className={`pb-3 text-sm font-medium transition-colors ${activeTab === 'Engagement' ? 'text-rose-500 border-b-2 border-rose-500 -mb-px' : 'text-zinc-400 hover:text-white'}`}
        >
          Engagement & Content
        </button>
        <button 
          onClick={() => setActiveTab('Sports')}
          className={`pb-3 text-sm font-medium transition-colors flex items-center gap-2 ${activeTab === 'Sports' ? 'text-rose-500 border-b-2 border-rose-500 -mb-px' : 'text-zinc-400 hover:text-white'}`}
        >
          <Trophy size={16} /> Sports Analytics & Monitoring
        </button>
      </div>

      {activeTab === 'Financial' && (
        <div className="space-y-6">
          <div className="grid grid-cols-1 md:grid-cols-3 gap-6">
            <div className="bg-zinc-900 border border-zinc-800 rounded-xl p-6">
              <div className="flex items-center gap-3 text-zinc-400 mb-2"><DollarSign size={18}/> Gross Revenue</div>
              <div className="text-3xl font-bold text-white">$124,500.00</div>
              <div className="text-emerald-400 text-sm mt-2">+14% vs last month</div>
            </div>
            <div className="bg-zinc-900 border border-zinc-800 rounded-xl p-6">
              <div className="flex items-center gap-3 text-zinc-400 mb-2"><Activity size={18}/> Successful Payments</div>
              <div className="text-3xl font-bold text-white">12,402</div>
              <div className="text-emerald-400 text-sm mt-2">98.2% Success Rate</div>
            </div>
            <div className="bg-zinc-900 border border-zinc-800 rounded-xl p-6">
              <div className="flex items-center gap-3 text-zinc-400 mb-2"><Users size={18}/> User Retention</div>
              <div className="text-3xl font-bold text-white">92.4%</div>
              <div className="text-emerald-400 text-sm mt-2">+2.1% vs last month</div>
            </div>
          </div>
        </div>
      )}

      {activeTab === 'Engagement' && (
        <div className="space-y-6">
           <div className="grid grid-cols-1 md:grid-cols-3 gap-6">
            <div className="bg-zinc-900 border border-zinc-800 rounded-xl p-6">
              <div className="flex items-center gap-3 text-zinc-400 mb-2"><Clock size={18}/> Total Watch Time</div>
              <div className="text-3xl font-bold text-white">4.2M Hours</div>
              <div className="text-emerald-400 text-sm mt-2">+8% vs last month</div>
            </div>
            <div className="bg-zinc-900 border border-zinc-800 rounded-xl p-6">
              <div className="flex items-center gap-3 text-zinc-400 mb-2"><Download size={18}/> Offline Downloads</div>
              <div className="text-3xl font-bold text-white">845,210</div>
              <div className="text-emerald-400 text-sm mt-2">Data saved: 1.2 PB</div>
            </div>
            <div className="bg-zinc-900 border border-zinc-800 rounded-xl p-6">
              <div className="flex items-center gap-3 text-zinc-400 mb-2"><PlaySquare size={18}/> Popular Genre</div>
              <div className="text-3xl font-bold text-white">Action</div>
              <div className="text-zinc-400 text-sm mt-2">Followed by Comedy</div>
            </div>
          </div>
        </div>
      )}

      {activeTab === 'Sports' && (
        <div className="space-y-6">
          {/* AI Insights Banner */}
          <div className="bg-gradient-to-r from-rose-500/20 to-purple-600/20 border border-rose-500/30 rounded-xl p-6 relative overflow-hidden">
            <div className="absolute top-0 right-0 p-4 opacity-20">
              <Sparkles size={64} className="text-rose-400" />
            </div>
            <h3 className="text-lg font-bold text-white flex items-center gap-2 mb-3">
              <Sparkles className="text-rose-400" size={20} /> AI Business Insights
            </h3>
            <div className="space-y-2 relative z-10">
              <p className="text-rose-100 flex items-center gap-2">
                <TrendingUp size={16} className="text-emerald-400" /> 
                <strong className="text-white">Revenue increased 18%</strong> this week, driven by the Premier League derbies.
              </p>
              <p className="text-rose-100 flex items-center gap-2">
                <Trophy size={16} className="text-rose-400" /> 
                <strong className="text-white">Liverpool generated 40%</strong> of today's total sports viewership.
              </p>
            </div>
          </div>

          {/* Primary Dashboard Metrics */}
          <div className="grid grid-cols-2 md:grid-cols-4 gap-4">
            <div className="bg-zinc-900 border border-zinc-800 rounded-xl p-5">
              <div className="text-zinc-400 text-sm mb-1 flex items-center justify-between">
                <span>Today's Revenue</span> <DollarSign size={14} className="text-emerald-400"/>
              </div>
              <div className="text-2xl font-bold text-white">$42,850</div>
              <div className="text-emerald-400 text-xs mt-1">+18% vs Yesterday</div>
            </div>
            <div className="bg-zinc-900 border border-zinc-800 rounded-xl p-5">
              <div className="text-zinc-400 text-sm mb-1 flex items-center justify-between">
                <span>Today's Viewers</span> <Users size={14} className="text-blue-400"/>
              </div>
              <div className="text-2xl font-bold text-white">1.2M</div>
              <div className="text-emerald-400 text-xs mt-1">+12% vs Yesterday</div>
            </div>
            <div className="bg-zinc-900 border border-zinc-800 rounded-xl p-5">
              <div className="text-zinc-400 text-sm mb-1 flex items-center justify-between">
                <span>Peak Concurrent Users</span> <Activity size={14} className="text-rose-400"/>
              </div>
              <div className="text-2xl font-bold text-white">450K</div>
              <div className="text-zinc-400 text-xs mt-1">During LIV vs CHE</div>
            </div>
            <div className="bg-zinc-900 border border-zinc-800 rounded-xl p-5">
              <div className="text-zinc-400 text-sm mb-1 flex items-center justify-between">
                <span>Subscription Growth</span> <TrendingUp size={14} className="text-emerald-400"/>
              </div>
              <div className="text-2xl font-bold text-white">+8,240</div>
              <div className="text-emerald-400 text-xs mt-1">New paid users today</div>
            </div>
          </div>

          {/* Secondary Telemetry Grid */}
          <div className="grid grid-cols-1 md:grid-cols-2 gap-6">
            
            {/* Top Content */}
            <div className="bg-zinc-900 border border-zinc-800 rounded-xl p-6 space-y-4">
              <h4 className="text-lg font-bold text-white border-b border-zinc-800 pb-2">Content Performance</h4>
              
              <div className="flex justify-between items-center">
                <span className="text-zinc-400 text-sm">Most Watched Match</span>
                <span className="text-white font-medium">LIV vs CHE (820K)</span>
              </div>
              <div className="flex justify-between items-center">
                <span className="text-zinc-400 text-sm">Most Popular League</span>
                <span className="text-white font-medium">Premier League</span>
              </div>
              <div className="flex justify-between items-center">
                <span className="text-zinc-400 text-sm">Trending Match (Active)</span>
                <span className="text-emerald-400 font-medium">ARS vs MCI</span>
              </div>
              <div className="flex justify-between items-center">
                <span className="text-zinc-400 text-sm">Total Watch Time (Today)</span>
                <span className="text-white font-medium">1.8M Hours</span>
              </div>
            </div>

            {/* Technical Telemetry */}
            <div className="bg-zinc-900 border border-zinc-800 rounded-xl p-6 space-y-4">
              <h4 className="text-lg font-bold text-white border-b border-zinc-800 pb-2 flex justify-between items-center">
                <span>System Telemetry</span>
                <Activity size={16} className="text-emerald-400" />
              </h4>
              
              <div className="flex justify-between items-center">
                <span className="text-zinc-400 text-sm">Total Bandwidth</span>
                <span className="text-white font-medium">420 TB</span>
              </div>
              <div className="flex justify-between items-center">
                <span className="text-zinc-400 text-sm">API Usage / Requests</span>
                <span className="text-white font-medium">18.4M / hr</span>
              </div>
              <div className="flex justify-between items-center">
                <span className="text-zinc-400 text-sm">Playback Errors (Auto-recovered)</span>
                <span className="text-rose-400 font-medium flex items-center gap-1"><AlertTriangle size={12}/> 0.04%</span>
              </div>
              <div className="flex justify-between items-center">
                <span className="text-zinc-400 text-sm">Top Device Types</span>
                <span className="text-white font-medium flex items-center gap-2"><Smartphone size={14}/> Mobile (68%)</span>
              </div>
              <div className="flex justify-between items-center">
                <span className="text-zinc-400 text-sm">Top Region</span>
                <span className="text-white font-medium flex items-center gap-2"><Globe size={14}/> United Kingdom</span>
              </div>
            </div>

          </div>
        </div>
      )}

    </div>
  )
}
