import React from 'react'
import { Star, TrendingUp, AlertOctagon, Trash2, Shield } from 'lucide-react'

export default function Ratings() {
  const topRated = [
    { id: 1, title: 'Inception', score: 4.9, total: 12450 },
    { id: 2, title: 'Interstellar', score: 4.8, total: 9820 },
    { id: 3, title: 'The Dark Knight', score: 4.8, total: 15300 },
  ]

  const flagged = [
    { id: 1, title: 'Controversial Doc', reason: 'Review Bombing Detected (500 1-star ratings in 10 mins)', actionReq: true },
  ]

  return (
    <div className="space-y-6 animate-in">
      <div className="flex items-center justify-between border-b border-surface-800 pb-4">
        <h2 className="text-2xl font-bold text-white flex items-center gap-2">
          <Star className="text-brand-400" /> Ratings & Reviews
        </h2>
      </div>

      <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
        <div className="card p-6">
          <h3 className="text-lg font-semibold text-white mb-4 flex items-center gap-2">
            <TrendingUp size={18} className="text-emerald-400" /> Highest Rated Content
          </h3>
          <div className="space-y-4">
            {topRated.map((item, i) => (
              <div key={item.id} className="flex items-center justify-between p-3 rounded-lg bg-surface-900/50 border border-surface-800">
                <div className="flex items-center gap-3">
                  <span className="text-xl font-bold text-surface-600 w-6">{i + 1}</span>
                  <div>
                    <p className="font-medium text-white">{item.title}</p>
                    <p className="text-xs text-surface-400">{item.total.toLocaleString()} reviews</p>
                  </div>
                </div>
                <div className="flex items-center gap-1 bg-amber-500/10 px-3 py-1 rounded-full border border-amber-500/20">
                  <Star size={14} className="text-amber-400 fill-amber-400" />
                  <span className="font-bold text-amber-400">{item.score}</span>
                </div>
              </div>
            ))}
          </div>
        </div>

        <div className="card p-6 border border-red-500/20 relative overflow-hidden">
          <div className="absolute top-0 right-0 p-4 opacity-5 pointer-events-none">
            <Shield size={120} />
          </div>
          <h3 className="text-lg font-semibold text-white mb-4 flex items-center gap-2">
            <AlertOctagon size={18} className="text-red-400" /> Abuse Detection
          </h3>
          <p className="text-sm text-surface-300 mb-4">
            Our AI automatically monitors for unnatural rating velocity and review bombing campaigns.
          </p>
          
          <div className="space-y-4 relative z-10">
            {flagged.map((item) => (
              <div key={item.id} className="p-4 rounded-lg bg-red-500/10 border border-red-500/30">
                <div className="flex justify-between items-start mb-2">
                  <span className="font-bold text-white">{item.title}</span>
                  <span className="text-xs font-bold bg-red-500 text-white px-2 py-0.5 rounded">ACTION REQUIRED</span>
                </div>
                <p className="text-sm text-red-200 mb-4">{item.reason}</p>
                
                <div className="flex gap-2">
                  <button className="btn-primary bg-red-600 hover:bg-red-500 flex items-center gap-2 py-1.5 text-sm">
                    <Trash2 size={14} /> Purge Fake Ratings
                  </button>
                  <button className="btn-secondary flex items-center gap-2 py-1.5 text-sm">
                    Ignore
                  </button>
                </div>
              </div>
            ))}
            {flagged.length === 0 && (
              <div className="p-4 text-center text-emerald-400 bg-emerald-500/10 rounded-lg border border-emerald-500/20">
                No anomalous rating activity detected.
              </div>
            )}
          </div>
        </div>
      </div>
    </div>
  )
}
