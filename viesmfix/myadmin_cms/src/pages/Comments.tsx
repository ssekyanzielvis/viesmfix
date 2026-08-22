import React from 'react'
import { MessageSquare, Check, Trash2, Pin, ShieldBan, AlertTriangle } from 'lucide-react'

export default function Comments() {
  const comments = [
    { id: 1, user: 'movie_fan99', movie: 'Inception', text: 'Mind blowing ending!', status: 'Pending', flagged: false },
    { id: 2, user: 'troll_bot', movie: 'Dunkirk', text: 'This movie is literal trash worst thing ever.', status: 'Pending', flagged: true },
    { id: 3, user: 'cinema_lover', movie: 'Interstellar', text: 'The soundtrack by Hans Zimmer is unmatched.', status: 'Approved', flagged: false },
  ]

  return (
    <div className="space-y-6 animate-in">
      <div className="flex items-center justify-between border-b border-surface-800 pb-4">
        <h2 className="text-2xl font-bold text-white flex items-center gap-2">
          <MessageSquare className="text-brand-400" /> Moderation Queue
        </h2>
        <div className="flex gap-2">
          <button className="btn-secondary text-sm">Auto-Approve All</button>
        </div>
      </div>

      <div className="space-y-4">
        {comments.map((comment) => (
          <div key={comment.id} className={`card p-4 flex gap-4 ${comment.flagged ? 'border border-red-500/50 bg-red-500/5' : ''}`}>
            <div className="w-10 h-10 rounded-full bg-surface-800 flex items-center justify-center flex-shrink-0">
              <span className="text-surface-400 font-bold">{comment.user.charAt(0).toUpperCase()}</span>
            </div>
            
            <div className="flex-1">
              <div className="flex items-center justify-between mb-1">
                <div className="flex items-center gap-2">
                  <span className="font-medium text-white">{comment.user}</span>
                  <span className="text-xs text-surface-500">on <span className="text-brand-400">{comment.movie}</span></span>
                  {comment.flagged && (
                    <span className="flex items-center gap-1 text-[10px] font-bold uppercase tracking-wider text-red-400 bg-red-500/10 px-2 py-0.5 rounded">
                      <AlertTriangle size={10} /> AI Flagged
                    </span>
                  )}
                </div>
                <span className={`text-xs ${comment.status === 'Approved' ? 'text-emerald-400' : 'text-amber-400'}`}>
                  {comment.status}
                </span>
              </div>
              
              <p className="text-surface-200 text-sm mb-4">{comment.text}</p>
              
              <div className="flex items-center gap-2">
                <button className="flex items-center gap-1.5 text-xs font-medium px-3 py-1.5 rounded bg-surface-800 hover:bg-emerald-500/20 hover:text-emerald-400 text-surface-300 transition-colors">
                  <Check size={14} /> Approve
                </button>
                <button className="flex items-center gap-1.5 text-xs font-medium px-3 py-1.5 rounded bg-surface-800 hover:bg-red-500/20 hover:text-red-400 text-surface-300 transition-colors">
                  <Trash2 size={14} /> Delete
                </button>
                <button className="flex items-center gap-1.5 text-xs font-medium px-3 py-1.5 rounded bg-surface-800 hover:bg-blue-500/20 hover:text-blue-400 text-surface-300 transition-colors">
                  <Pin size={14} /> Pin
                </button>
                <div className="h-4 w-px bg-surface-700 mx-1"></div>
                <button className="flex items-center gap-1.5 text-xs font-medium px-3 py-1.5 rounded bg-surface-800 hover:bg-red-500/20 hover:text-red-400 text-surface-300 transition-colors">
                  <ShieldBan size={14} /> Ban User
                </button>
              </div>
            </div>
          </div>
        ))}
      </div>
    </div>
  )
}
