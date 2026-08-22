import React, { useState } from 'react'
import { Activity, Users, DollarSign, Server, TrendingUp, Radio, Loader2, CheckCircle2 } from 'lucide-react'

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
        <div className="absolute top-0 right-0 mt-2 mr-4 flex items-center gap-2 px-4 py-3 rounded-lg bg-emerald-500/10 border border-emerald-500/20 text-emerald-400 z-50 animate-in fade-in slide-in-from-top-4">
          <CheckCircle2 size={16} /> {success}
        </div>
      )}
      <div className="flex items-center justify-between">
        <h2 className="text-2xl font-bold text-white tracking-tight">Platform Overview</h2>
        <button 
          onClick={handleGenerateReport} 
          disabled={generating}
          className="btn-primary flex items-center gap-2 shadow-glow disabled:opacity-50 transition-all"
        >
          {generating ? <Loader2 size={16} className="animate-spin" /> : <Activity size={16} />} 
          {generating ? 'Generating...' : 'Generate Report'}
        </button>
      </div>

      <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-4 gap-6">
        {stats.map((stat, i) => (
          <div key={i} className="glass-card p-6 flex flex-col relative overflow-hidden group">
            {/* Subtle glow effect behind card */}
            <div className="absolute -inset-1 bg-gradient-to-r from-brand-500/20 to-purple-600/20 rounded-2xl blur-xl opacity-0 group-hover:opacity-100 transition duration-500"></div>
            
            <div className="relative z-10 flex items-center justify-between text-surface-400 mb-4">
              <span className="font-medium">{stat.label}</span>
              <div className="p-2 rounded-lg bg-surface-800/80 border border-surface-700/50">
                <stat.icon size={20} className="text-brand-400" />
              </div>
            </div>
            <div className="relative z-10 flex items-end justify-between mt-auto">
              <span className="text-3xl font-bold text-white tracking-tight">{stat.value}</span>
              <span className="text-sm font-medium text-emerald-400 bg-emerald-500/10 px-2 py-1 rounded-full border border-emerald-500/20">{stat.trend}</span>
            </div>
          </div>
        ))}
      </div>

      <div className="grid grid-cols-1 lg:grid-cols-3 gap-6">
        <div className="lg:col-span-2 glass-card p-6 border border-brand-500/10">
          <div className="flex items-center gap-2 mb-6 text-white font-semibold">
            <div className="p-1.5 rounded-lg bg-brand-500/20 text-brand-400">
              <TrendingUp size={18} />
            </div>
            Trending Content Right Now
          </div>
          <div className="overflow-x-auto">
            <table className="w-full text-left text-sm text-surface-100">
              <thead className="text-xs uppercase bg-surface-900/50 text-surface-400 border-b border-surface-800">
                <tr>
                  <th className="px-4 py-3 font-semibold tracking-wider">Title</th>
                  <th className="px-4 py-3 font-semibold tracking-wider">Type</th>
                  <th className="px-4 py-3 font-semibold tracking-wider">Current Viewers</th>
                  <th className="px-4 py-3 font-semibold tracking-wider">Status</th>
                </tr>
              </thead>
              <tbody>
                {trending.map((item, i) => (
                  <tr key={i} className="border-b border-surface-800/50 hover:bg-surface-800/50 transition-colors group">
                    <td className="px-4 py-4 font-medium text-white group-hover:text-brand-400 transition-colors">{item.title}</td>
                    <td className="px-4 py-4">
                      <span className="px-2.5 py-1 rounded-full bg-surface-800 text-xs border border-surface-700 font-medium text-surface-300">{item.type}</span>
                    </td>
                    <td className="px-4 py-4 text-emerald-400 font-medium">{item.views}</td>
                    <td className="px-4 py-4">
                      <span className="flex items-center gap-2 text-brand-400 font-medium bg-brand-500/10 w-fit px-2.5 py-1 rounded-full border border-brand-500/20">
                        <span className="w-1.5 h-1.5 rounded-full bg-brand-400 animate-pulse" />
                        {item.status}
                      </span>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>

        <div className="glass-card p-6 flex flex-col relative overflow-hidden">
          <div className="absolute top-0 right-0 w-32 h-32 bg-emerald-500/5 rounded-full blur-3xl" />
          
          <h3 className="text-lg font-semibold text-white mb-6 flex items-center gap-2">
            <Server size={18} className="text-surface-400" /> Server Status
          </h3>
          <div className="space-y-4 flex-1">
            {['API Gateway', 'Video CDNs', 'Database Cluster', 'Auth Service'].map((svc, i) => (
              <div key={i} className="flex items-center justify-between p-3.5 rounded-xl bg-surface-900/50 border border-surface-800/50 hover:border-surface-700 transition-colors">
                <span className="text-surface-200 font-medium">{svc}</span>
                <span className="flex items-center gap-2 text-xs font-semibold text-emerald-400 bg-emerald-500/10 px-2.5 py-1 rounded-full border border-emerald-500/20">
                  <span className="w-1.5 h-1.5 rounded-full bg-emerald-400" /> Healthy
                </span>
              </div>
            ))}
          </div>
        </div>
      </div>
    </div>
  )
}
