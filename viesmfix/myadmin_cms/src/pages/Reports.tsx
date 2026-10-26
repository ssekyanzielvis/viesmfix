import React, { useState } from 'react'
import { ClipboardList, Download, DollarSign, Activity, Clock, Users, PlaySquare, Trophy, AlertTriangle, Globe, Smartphone, Sparkles, TrendingUp } from 'lucide-react'

export default function Reports() {
  const [activeTab, setActiveTab] = useState<'Financial' | 'Engagement' | 'Sports'>('Sports')

  return (
    <div className="space-y-6 animate-in">
      <div className="flex items-center justify-between border-b border-zinc-200 dark:border-surface-800 pb-4">
        <div>
          <h2 className="text-2xl font-bold text-zinc-900 dark:text-white flex items-center gap-2">
            <ClipboardList className="text-zinc-900 dark:text-white" size={24} /> Business Intelligence & Reports
          </h2>
          <p className="text-sm text-zinc-500 dark:text-zinc-400 mt-1">Exportable telemetry, subscriber retention metrics, and real-time viewership analytics.</p>
        </div>
        <button className="btn-primary flex items-center gap-2 text-sm px-4 py-2 rounded-lg transition-colors cursor-pointer">
          <Download size={16} /> Export CSV
        </button>
      </div>

      {/* Tabs */}
      <div className="flex gap-4 border-b border-zinc-200 dark:border-surface-800">
        <button 
          onClick={() => setActiveTab('Financial')}
          className={`pb-3 text-sm font-semibold transition-colors cursor-pointer ${
            activeTab === 'Financial' 
              ? 'text-zinc-950 dark:text-white border-b-2 border-zinc-950 dark:border-white -mb-px' 
              : 'text-zinc-500 dark:text-zinc-400 hover:text-zinc-900 dark:hover:text-white'
          }`}
        >
          Financial & Growth
        </button>
        <button 
          onClick={() => setActiveTab('Engagement')}
          className={`pb-3 text-sm font-semibold transition-colors cursor-pointer ${
            activeTab === 'Engagement' 
              ? 'text-zinc-950 dark:text-white border-b-2 border-zinc-950 dark:border-white -mb-px' 
              : 'text-zinc-500 dark:text-zinc-400 hover:text-zinc-900 dark:hover:text-white'
          }`}
        >
          Engagement & Content
        </button>
        <button 
          onClick={() => setActiveTab('Sports')}
          className={`pb-3 text-sm font-semibold transition-colors flex items-center gap-2 cursor-pointer ${
            activeTab === 'Sports' 
              ? 'text-zinc-950 dark:text-white border-b-2 border-zinc-950 dark:border-white -mb-px' 
              : 'text-zinc-500 dark:text-zinc-400 hover:text-zinc-900 dark:hover:text-white'
          }`}
        >
          <Trophy size={16} /> Sports Analytics & Monitoring
        </button>
      </div>

      {activeTab === 'Financial' && (
        <div className="space-y-6">
          <div className="grid grid-cols-1 md:grid-cols-3 gap-6">
            <div className="metric-card p-6">
              <div className="flex items-center gap-3 text-zinc-500 dark:text-zinc-400 mb-2"><DollarSign size={18}/> Gross Revenue</div>
              <div className="text-3xl font-bold text-zinc-900 dark:text-white">$124,500.00</div>
              <div className="text-emerald-600 dark:text-emerald-400 text-sm mt-2 font-medium">+14% vs last month</div>
            </div>
            <div className="metric-card p-6">
              <div className="flex items-center gap-3 text-zinc-500 dark:text-zinc-400 mb-2"><Activity size={18}/> Successful Payments</div>
              <div className="text-3xl font-bold text-zinc-900 dark:text-white">12,402</div>
              <div className="text-emerald-600 dark:text-emerald-400 text-sm mt-2 font-medium">98.2% Success Rate</div>
            </div>
            <div className="metric-card p-6">
              <div className="flex items-center gap-3 text-zinc-500 dark:text-zinc-400 mb-2"><Users size={18}/> User Retention</div>
              <div className="text-3xl font-bold text-zinc-900 dark:text-white">92.4%</div>
              <div className="text-emerald-600 dark:text-emerald-400 text-sm mt-2 font-medium">+2.1% vs last month</div>
            </div>
          </div>
        </div>
      )}

      {activeTab === 'Engagement' && (
        <div className="space-y-6">
          <div className="grid grid-cols-1 md:grid-cols-3 gap-6">
            <div className="metric-card p-6">
              <div className="flex items-center gap-3 text-zinc-500 dark:text-zinc-400 mb-2"><Clock size={18}/> Total Watch Time</div>
              <div className="text-3xl font-bold text-zinc-900 dark:text-white">4.2M Hours</div>
              <div className="text-emerald-600 dark:text-emerald-400 text-sm mt-2 font-medium">+8% vs last month</div>
            </div>
            <div className="metric-card p-6">
              <div className="flex items-center gap-3 text-zinc-500 dark:text-zinc-400 mb-2"><Download size={18}/> Offline Downloads</div>
              <div className="text-3xl font-bold text-zinc-900 dark:text-white">845,210</div>
              <div className="text-emerald-600 dark:text-emerald-400 text-sm mt-2 font-medium">Data saved: 1.2 PB</div>
            </div>
            <div className="metric-card p-6">
              <div className="flex items-center gap-3 text-zinc-500 dark:text-zinc-400 mb-2"><PlaySquare size={18}/> Popular Genre</div>
              <div className="text-3xl font-bold text-zinc-900 dark:text-white">Action</div>
              <div className="text-zinc-500 dark:text-zinc-400 text-sm mt-2">Followed by Comedy</div>
            </div>
          </div>
        </div>
      )}

      {activeTab === 'Sports' && (
        <div className="space-y-6">
          {/* Clean Monochrome AI Insights Banner */}
          <div className="bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800 rounded-xl p-6 relative overflow-hidden shadow-sm transition-colors">
            <div className="absolute top-0 right-0 p-4 opacity-5 dark:opacity-10 pointer-events-none">
              <Sparkles size={64} className="text-zinc-900 dark:text-white" />
            </div>
            <h3 className="text-lg font-bold text-zinc-900 dark:text-white flex items-center gap-2 mb-3">
              <Sparkles className="text-zinc-900 dark:text-white" size={20} /> AI Business Insights
            </h3>
            <div className="space-y-2 relative z-10 text-sm">
              <p className="text-zinc-600 dark:text-zinc-300 flex items-center gap-2">
                <TrendingUp size={16} className="text-zinc-900 dark:text-white shrink-0" /> 
                <strong className="text-zinc-900 dark:text-white font-semibold">Revenue increased 18%</strong> this week, driven by the Premier League derbies.
              </p>
              <p className="text-zinc-600 dark:text-zinc-300 flex items-center gap-2">
                <Trophy size={16} className="text-zinc-900 dark:text-white shrink-0" /> 
                <strong className="text-zinc-900 dark:text-white font-semibold">Liverpool generated 40%</strong> of today's total sports viewership.
              </p>
            </div>
          </div>

          {/* Primary Dashboard Metrics */}
          <div className="grid grid-cols-2 md:grid-cols-4 gap-4">
            <div className="metric-card p-5">
              <div className="text-zinc-500 dark:text-zinc-400 text-xs font-semibold uppercase tracking-wider mb-1 flex items-center justify-between">
                <span>Today's Revenue</span> <DollarSign size={14} className="text-zinc-800 dark:text-zinc-200"/>
              </div>
              <div className="text-2xl font-bold text-zinc-900 dark:text-white">$42,850</div>
              <div className="text-emerald-600 dark:text-emerald-400 text-xs mt-1 font-medium">+18% vs Yesterday</div>
            </div>
            <div className="metric-card p-5">
              <div className="text-zinc-500 dark:text-zinc-400 text-xs font-semibold uppercase tracking-wider mb-1 flex items-center justify-between">
                <span>Today's Viewers</span> <Users size={14} className="text-zinc-800 dark:text-zinc-200"/>
              </div>
              <div className="text-2xl font-bold text-zinc-900 dark:text-white">1.2M</div>
              <div className="text-emerald-600 dark:text-emerald-400 text-xs mt-1 font-medium">+12% vs Yesterday</div>
            </div>
            <div className="metric-card p-5">
              <div className="text-zinc-500 dark:text-zinc-400 text-xs font-semibold uppercase tracking-wider mb-1 flex items-center justify-between">
                <span>Peak Concurrent</span> <Activity size={14} className="text-zinc-800 dark:text-zinc-200"/>
              </div>
              <div className="text-2xl font-bold text-zinc-900 dark:text-white">450K</div>
              <div className="text-zinc-500 dark:text-zinc-400 text-xs mt-1">During LIV vs CHE</div>
            </div>
            <div className="metric-card p-5">
              <div className="text-zinc-500 dark:text-zinc-400 text-xs font-semibold uppercase tracking-wider mb-1 flex items-center justify-between">
                <span>Sub Growth</span> <TrendingUp size={14} className="text-emerald-500 dark:text-emerald-400"/>
              </div>
              <div className="text-2xl font-bold text-zinc-900 dark:text-white">+8,240</div>
              <div className="text-emerald-600 dark:text-emerald-400 text-xs mt-1 font-medium">New paid users today</div>
            </div>
          </div>

          {/* Secondary Telemetry Grid */}
          <div className="grid grid-cols-1 md:grid-cols-2 gap-6">
            {/* Top Content */}
            <div className="glass-card p-6 space-y-4">
              <h4 className="text-base font-bold text-zinc-900 dark:text-white border-b border-zinc-200 dark:border-zinc-800 pb-3">
                Content Performance
              </h4>
              
              <div className="flex justify-between items-center text-sm">
                <span className="text-zinc-500 dark:text-zinc-400">Most Watched Match</span>
                <span className="text-zinc-900 dark:text-white font-semibold">LIV vs CHE (820K)</span>
              </div>
              <div className="flex justify-between items-center text-sm">
                <span className="text-zinc-500 dark:text-zinc-400">Most Popular League</span>
                <span className="text-zinc-900 dark:text-white font-semibold">Premier League</span>
              </div>
              <div className="flex justify-between items-center text-sm">
                <span className="text-zinc-500 dark:text-zinc-400">Trending Match (Active)</span>
                <span className="text-emerald-600 dark:text-emerald-400 font-semibold">ARS vs MCI</span>
              </div>
              <div className="flex justify-between items-center text-sm">
                <span className="text-zinc-500 dark:text-zinc-400">Total Watch Time (Today)</span>
                <span className="text-zinc-900 dark:text-white font-semibold">1.8M Hours</span>
              </div>
            </div>

            {/* Technical Telemetry */}
            <div className="glass-card p-6 space-y-4">
              <h4 className="text-base font-bold text-zinc-900 dark:text-white border-b border-zinc-200 dark:border-zinc-800 pb-3 flex justify-between items-center">
                <span>System Telemetry</span>
                <Activity size={16} className="text-emerald-500 dark:text-emerald-400" />
              </h4>
              
              <div className="flex justify-between items-center text-sm">
                <span className="text-zinc-500 dark:text-zinc-400">Total Bandwidth</span>
                <span className="text-zinc-900 dark:text-white font-semibold">420 TB</span>
              </div>
              <div className="flex justify-between items-center text-sm">
                <span className="text-zinc-500 dark:text-zinc-400">API Usage / Requests</span>
                <span className="text-zinc-900 dark:text-white font-semibold">18.4M / hr</span>
              </div>
              <div className="flex justify-between items-center text-sm">
                <span className="text-zinc-500 dark:text-zinc-400">Playback Errors (Auto-recovered)</span>
                <span className="text-rose-600 dark:text-rose-400 font-semibold flex items-center gap-1"><AlertTriangle size={14}/> 0.04%</span>
              </div>
              <div className="flex justify-between items-center text-sm">
                <span className="text-zinc-500 dark:text-zinc-400">Top Device Types</span>
                <span className="text-zinc-900 dark:text-white font-semibold flex items-center gap-2"><Smartphone size={14}/> Mobile (68%)</span>
              </div>
              <div className="flex justify-between items-center text-sm">
                <span className="text-zinc-500 dark:text-zinc-400">Top Region</span>
                <span className="text-zinc-900 dark:text-white font-semibold flex items-center gap-2"><Globe size={14}/> United Kingdom</span>
              </div>
            </div>
          </div>
        </div>
      )}
    </div>
  )
}
