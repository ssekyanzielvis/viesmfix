import React, { useState } from 'react'
import { Bell, Send, CalendarClock, Globe, Users } from 'lucide-react'

export default function Notifications() {
  const [target, setTarget] = useState('everyone')
  
  return (
    <div className="space-y-6 animate-in">
      <div className="flex items-center justify-between border-b border-surface-800 pb-4">
        <h2 className="text-2xl font-bold text-white flex items-center gap-2">
          <Bell className="text-brand-400" /> Push Notifications
        </h2>
      </div>

      <div className="grid grid-cols-1 lg:grid-cols-3 gap-6">
        <div className="lg:col-span-2 card p-6">
          <h3 className="text-lg font-semibold text-white mb-6">Compose Message</h3>
          
          <div className="space-y-4">
            <div>
              <label className="block text-sm font-medium text-surface-300 mb-1">Title</label>
              <input type="text" placeholder="e.g. New Season Available!" className="w-full bg-surface-900 border border-surface-700 rounded-lg p-3 text-white focus:outline-none focus:border-brand-500 transition-colors" />
            </div>
            <div>
              <label className="block text-sm font-medium text-surface-300 mb-1">Message Body</label>
              <textarea rows={4} placeholder="Type your message here..." className="w-full bg-surface-900 border border-surface-700 rounded-lg p-3 text-white focus:outline-none focus:border-brand-500 transition-colors resize-none"></textarea>
            </div>
            
            <div className="pt-4 border-t border-surface-800">
              <label className="block text-sm font-medium text-surface-300 mb-3">Target Audience</label>
              <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
                <button 
                  onClick={() => setTarget('everyone')}
                  className={`flex flex-col items-center justify-center gap-2 p-4 rounded-xl border-2 transition-colors ${target === 'everyone' ? 'border-brand-500 bg-brand-500/10' : 'border-surface-700 hover:border-surface-600 bg-surface-900/50'}`}
                >
                  <Globe size={24} className={target === 'everyone' ? 'text-brand-400' : 'text-surface-400'} />
                  <span className={target === 'everyone' ? 'text-brand-400 font-medium' : 'text-surface-300'}>Everyone</span>
                </button>
                <button 
                  onClick={() => setTarget('subscribers')}
                  className={`flex flex-col items-center justify-center gap-2 p-4 rounded-xl border-2 transition-colors ${target === 'subscribers' ? 'border-brand-500 bg-brand-500/10' : 'border-surface-700 hover:border-surface-600 bg-surface-900/50'}`}
                >
                  <Users size={24} className={target === 'subscribers' ? 'text-brand-400' : 'text-surface-400'} />
                  <span className={target === 'subscribers' ? 'text-brand-400 font-medium' : 'text-surface-300'}>Premium Subs</span>
                </button>
                <button 
                  onClick={() => setTarget('country')}
                  className={`flex flex-col items-center justify-center gap-2 p-4 rounded-xl border-2 transition-colors ${target === 'country' ? 'border-brand-500 bg-brand-500/10' : 'border-surface-700 hover:border-surface-600 bg-surface-900/50'}`}
                >
                  <Globe size={24} className={target === 'country' ? 'text-brand-400' : 'text-surface-400'} />
                  <span className={target === 'country' ? 'text-brand-400 font-medium' : 'text-surface-300'}>Specific Country</span>
                </button>
              </div>
            </div>

            {target === 'country' && (
              <div className="pt-2 animate-in fade-in">
                <label className="block text-sm font-medium text-surface-300 mb-1">Select Country</label>
                <select className="w-full bg-surface-900 border border-surface-700 rounded-lg p-3 text-white focus:outline-none focus:border-brand-500 transition-colors">
                  <option>Uganda</option>
                  <option>Kenya</option>
                  <option>Nigeria</option>
                  <option>South Africa</option>
                </select>
              </div>
            )}
            
            <div className="pt-6 flex gap-4">
              <button className="flex-1 btn-primary flex justify-center items-center gap-2 py-3">
                <Send size={18} /> Send Now
              </button>
              <button className="flex-1 btn-secondary flex justify-center items-center gap-2 py-3 border border-surface-600">
                <CalendarClock size={18} /> Schedule
              </button>
            </div>
          </div>
        </div>
        
        <div className="card p-6">
          <h3 className="text-lg font-semibold text-white mb-4 border-b border-surface-800 pb-2">Recent Broadcasts</h3>
          <div className="space-y-4">
             <div className="p-3 rounded bg-surface-900/50 border-l-2 border-brand-500">
               <p className="font-medium text-white text-sm">System Maintenance at 2AM</p>
               <div className="flex justify-between items-center mt-2">
                 <span className="text-xs text-surface-400">Target: Everyone</span>
                 <span className="text-xs text-surface-500">2 hrs ago</span>
               </div>
             </div>
             <div className="p-3 rounded bg-surface-900/50 border-l-2 border-surface-600">
               <p className="font-medium text-white text-sm">Payment Failed - Retry Needed</p>
               <div className="flex justify-between items-center mt-2">
                 <span className="text-xs text-surface-400">Target: Subscribers</span>
                 <span className="text-xs text-surface-500">1 day ago</span>
               </div>
             </div>
          </div>
        </div>
      </div>
    </div>
  )
}
