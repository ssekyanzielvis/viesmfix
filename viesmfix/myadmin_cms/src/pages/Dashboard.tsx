import React, { useState } from 'react'
import { Activity, Users, DollarSign, Server, TrendingUp, Radio, Loader2, CheckCircle2, Sparkles, Trophy } from 'lucide-react'

export default function Dashboard() {
  const [generating, setGenerating] = useState(false)
  const [success, setSuccess] = useState('')

  const handleGenerateReport = () => {
    setGenerating(true)
    setTimeout(() => {
      // Mock CSV generation
      const csvData = "Date,Revenue,Active Users,Streams\n2026-07-01,$124500,84201,1204"
      const blob = new Blob([csvData], { type: 'text/csv' })
      const url = window.URL.createObjectURL(blob)
      const a = document.createElement('a')
      a.href = url
      a.download = `platform_report_${new Date().toISOString().split('T')[0]}.csv`
      a.click()
      window.URL.revokeObjectURL(url)
      
      setGenerating(false)
      setSuccess('Report generated successfully!')
      setTimeout(() => setSuccess(''), 3000)
    }, 1500)
  }

  const stats = [
    { label: 'Revenue (30d)', value: '$124,500', icon: DollarSign, trend: '+14%' },
    { label: 'Active Users', value: '84,201', icon: Users, trend: '+5%' },
    { label: 'Active Streams', value: '1,204', icon: Radio, trend: '+12%' },
    { label: 'Server Uptime', value: '99.99%', icon: Server, trend: 'Optimal' },
  ]

  const trending = [
    { title: 'The Matrix 4', type: 'Movie', views: '2.4M', status: 'Live' },
    { title: 'Breaking Bad', type: 'Series', views: '1.8M', status: 'Live' },
    { title: 'UCL Final', type: 'Sports', views: '4.2M', status: 'Live Now' },
    { title: 'CNN News', type: 'Live TV', views: '800K', status: 'Live Now' },
  ]

  return (
    <div className="space-y-6 animate-in relative">
      {success && (
        <div className="absolute top-0 right-0 mt-2 mr-4 flex items-center gap-2 px-4 py-3 rounded-lg bg-emerald-500/10 border border-emerald-500/20 text-emerald-600 dark:text-emerald-400 z-50 animate-in fade-in slide-in-from-top-4">
          <CheckCircle2 size={16} /> {success}
        </div>
      )}

      {/* Header */}
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-2xl font-bold text-zinc-900 dark:text-white tracking-tight">Platform Overview</h2>
          <p className="text-sm text-zinc-500 dark:text-zinc-400 mt-1">Real-time metrics, streaming activity, and automated AI insights.</p>
        </div>
        <button 
          onClick={handleGenerateReport} 
          disabled={generating}
          className="btn-primary flex items-center gap-2 disabled:opacity-50 transition-all cursor-pointer"
        >
          {generating ? <Loader2 size={16} className="animate-spin" /> : <Activity size={16} />} 
          {generating ? 'Generating...' : 'Export Report'}
        </button>
      </div>

      {/* Clean Monochrome AI Business Insights Banner */}
      <div className="bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800 rounded-xl p-6 relative overflow-hidden shadow-sm transition-colors">
        <div className="absolute top-0 right-0 p-4 opacity-5 dark:opacity-10 pointer-events-none">
          <Sparkles size={64} className="text-zinc-900 dark:text-white" />
        </div>
        <h3 className="text-base font-bold text-zinc-900 dark:text-white flex items-center gap-2 mb-3">
          <Sparkles className="text-zinc-900 dark:text-white" size={18} /> AI Business Insights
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

      {/* KPI Metric Cards */}
      <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-4 gap-6">
        {stats.map((stat, i) => (
          <div key={i} className="metric-card p-6 flex flex-col justify-between group">
            <div className="flex items-center justify-between text-zinc-500 dark:text-surface-400 mb-4">
              <span className="text-xs font-semibold uppercase tracking-wider">{stat.label}</span>
              <div className="p-2 rounded-lg bg-zinc-100 dark:bg-surface-800 border border-zinc-200 dark:border-surface-700/50 text-zinc-800 dark:text-white">
                <stat.icon size={18} />
              </div>
            </div>
            <div className="flex items-end justify-between mt-auto">
              <span className="text-3xl font-bold text-zinc-900 dark:text-white tracking-tight">{stat.value}</span>
              <span className="text-xs font-semibold text-emerald-600 dark:text-emerald-400 bg-emerald-500/10 px-2.5 py-1 rounded-full border border-emerald-500/20">{stat.trend}</span>
            </div>
          </div>
        ))}
      </div>

      {/* Main Grid: Trending & Server Status */}
      <div className="grid grid-cols-1 lg:grid-cols-3 gap-6">
        {/* Trending Table */}
        <div className="lg:col-span-2 glass-card p-6">
          <div className="flex items-center justify-between mb-6">
            <div className="flex items-center gap-2 text-zinc-900 dark:text-white font-semibold">
              <div className="p-1.5 rounded-lg bg-zinc-100 dark:bg-surface-800 text-zinc-900 dark:text-white">
                <TrendingUp size={18} />
              </div>
              Trending Content
            </div>
            <span className="text-xs font-medium text-zinc-500 dark:text-zinc-400">Updated 2m ago</span>
          </div>

          <div className="overflow-x-auto">
            <table className="data-table">
              <thead>
                <tr>
                  <th>Title</th>
                  <th>Type</th>
                  <th>Current Viewers</th>
                  <th>Status</th>
                </tr>
              </thead>
              <tbody>
                {trending.map((item, i) => (
                  <tr key={i} className="group">
                    <td className="font-semibold text-zinc-900 dark:text-white">{item.title}</td>
                    <td>
                      <span className="px-2.5 py-0.5 rounded-full bg-zinc-100 dark:bg-surface-800 text-xs border border-zinc-200 dark:border-surface-700 font-medium text-zinc-700 dark:text-surface-300">
                        {item.type}
                      </span>
                    </td>
                    <td className="text-emerald-600 dark:text-emerald-400 font-semibold">{item.views}</td>
                    <td>
                      <span className="flex items-center gap-2 text-zinc-800 dark:text-zinc-200 font-medium bg-zinc-100 dark:bg-white/10 w-fit px-2.5 py-0.5 rounded-full border border-zinc-200 dark:border-white/15 text-xs">
                        <span className="w-1.5 h-1.5 rounded-full bg-emerald-500 animate-pulse" />
                        {item.status}
                      </span>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>

        {/* Server Status */}
        <div className="glass-card p-6 flex flex-col">
          <div className="flex items-center justify-between mb-6">
            <h3 className="text-base font-semibold text-zinc-900 dark:text-white flex items-center gap-2">
              <Server size={18} className="text-zinc-500 dark:text-surface-400" /> Infrastructure
            </h3>
            <span className="text-xs text-emerald-600 dark:text-emerald-400 font-semibold">All Systems Go</span>
          </div>

          <div className="space-y-3 flex-1">
            {['API Gateway', 'Video CDNs', 'Supabase Database', 'Transcoding Engine', 'Auth Service'].map((svc, i) => (
              <div 
                key={i} 
                className="flex items-center justify-between p-3.5 rounded-xl bg-zinc-50 dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 hover:border-zinc-300 dark:hover:border-surface-700 transition-colors"
              >
                <span className="text-zinc-800 dark:text-surface-200 font-medium text-sm">{svc}</span>
                <span className="flex items-center gap-1.5 text-xs font-semibold text-emerald-600 dark:text-emerald-400 bg-emerald-500/10 px-2.5 py-0.5 rounded-full border border-emerald-500/20">
                  <span className="w-1.5 h-1.5 rounded-full bg-emerald-500" /> 99.9%
                </span>
              </div>
            ))}
          </div>
        </div>
      </div>
    </div>
  )
}
