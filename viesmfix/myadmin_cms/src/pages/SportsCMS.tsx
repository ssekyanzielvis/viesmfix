import { useState } from 'react'
import { Plus, Search, Trophy, Calendar, MapPin, Users, Video, DollarSign, MoreVertical, Settings } from 'lucide-react'

// Mock Data
const MOCK_MATCHES = [
  { id: 1, home: 'Liverpool', away: 'Chelsea', date: '2026-08-15 15:00', venue: 'Anfield', league: 'Premier League', status: 'Scheduled', streamAssigned: true },
  { id: 2, home: 'Arsenal', away: 'Man City', date: '2026-08-16 16:30', venue: 'Emirates', league: 'Premier League', status: 'Draft', streamAssigned: false },
]

export default function SportsCMS() {
  const [activeTab, setActiveTab] = useState('matches')
  const [showCreateModal, setShowCreateModal] = useState(false)

  return (
    <div className="space-y-6">
      <div className="flex justify-between items-center">
        <div>
          <h1 className="text-2xl md:text-3xl font-bold text-zinc-900 dark:text-white tracking-tight">Sports CMS</h1>
          <p className="text-zinc-500 dark:text-zinc-400 mt-1 text-sm">Manage leagues, matches, teams, and live broadcasts.</p>
        </div>
        <button 
          onClick={() => setShowCreateModal(true)}
          className="btn-primary"
        >
          <Plus className="w-4 h-4" />
          <span>Create Match</span>
        </button>
      </div>

      {/* Tabs */}
      <div className="flex space-x-1 bg-zinc-100 dark:bg-surface-900/50 p-1 rounded-xl border border-zinc-200 dark:border-surface-800/50 overflow-x-auto">
        {[
          { id: 'matches', icon: Calendar, label: 'Matches' },
          { id: 'leagues', icon: Trophy, label: 'Leagues' },
          { id: 'teams', icon: Users, label: 'Teams' },
          { id: 'venues', icon: MapPin, label: 'Venues' },
          { id: 'streams', icon: Video, label: 'Streams' },
          { id: 'ads', icon: DollarSign, label: 'Advertisements' },
        ].map((tab) => (
          <button
            key={tab.id}
            onClick={() => setActiveTab(tab.id)}
            className={`flex-1 flex items-center justify-center space-x-2 py-2 px-3 rounded-lg text-sm font-medium transition-all ${
              activeTab === tab.id 
                ? 'bg-white dark:bg-surface-800 text-zinc-900 dark:text-white shadow-sm font-semibold' 
                : 'text-zinc-600 dark:text-surface-400 hover:text-zinc-900 dark:hover:text-white hover:bg-zinc-200/50 dark:hover:bg-surface-800/50'
            }`}
          >
            <tab.icon className="w-4 h-4" />
            <span>{tab.label}</span>
          </button>
        ))}
      </div>

      {/* Content Area */}
      <div className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-xl overflow-hidden shadow-sm">
        {activeTab === 'matches' && (
          <div>
            <div className="p-4 border-b border-zinc-200 dark:border-surface-800 flex justify-between items-center bg-zinc-50/50 dark:bg-surface-900/50">
              <div className="relative w-64">
                <Search className="w-4 h-4 absolute left-3 top-1/2 -translate-y-1/2 text-zinc-400" />
                <input 
                  type="text" 
                  placeholder="Search matches..." 
                  className="input-field pl-9 py-1.5"
                />
              </div>
              <div className="flex space-x-2">
                <button className="p-2 bg-zinc-100 dark:bg-surface-800 hover:bg-zinc-200 dark:hover:bg-surface-700 rounded-lg text-zinc-600 dark:text-surface-400 transition-colors">
                  <Settings className="w-4 h-4" />
                </button>
              </div>
            </div>
            
            <div className="overflow-x-auto">
              <table className="data-table">
                <thead>
                  <tr>
                    <th>Matchup</th>
                    <th>League</th>
                    <th>Date & Time</th>
                    <th>Venue</th>
                    <th>Status</th>
                    <th>Stream</th>
                    <th></th>
                  </tr>
                </thead>
                <tbody>
                  {MOCK_MATCHES.map((match) => (
                    <tr key={match.id}>
                      <td>
                        <div className="flex items-center space-x-3">
                          <div className="w-8 h-8 rounded-full bg-zinc-100 dark:bg-surface-800 border border-zinc-200 dark:border-surface-700 flex items-center justify-center text-xs font-bold text-zinc-800 dark:text-zinc-200">
                            {match.home.substring(0,3).toUpperCase()}
                          </div>
                          <span className="text-zinc-400 font-bold text-xs">VS</span>
                          <div className="w-8 h-8 rounded-full bg-zinc-100 dark:bg-surface-800 border border-zinc-200 dark:border-surface-700 flex items-center justify-center text-xs font-bold text-zinc-800 dark:text-zinc-200">
                            {match.away.substring(0,3).toUpperCase()}
                          </div>
                          <span className="font-medium text-zinc-900 dark:text-white ml-2">{match.home} vs {match.away}</span>
                        </div>
                      </td>
                      <td className="text-zinc-600 dark:text-zinc-300">{match.league}</td>
                      <td className="text-zinc-600 dark:text-zinc-300">{match.date}</td>
                      <td className="text-zinc-500 dark:text-zinc-400">{match.venue}</td>
                      <td>
                        <span className={`badge ${
                          match.status === 'Scheduled' ? 'badge-green' : 'badge-amber'
                        }`}>
                          {match.status}
                        </span>
                      </td>
                      <td>
                        {match.streamAssigned ? (
                          <span className="flex items-center text-emerald-600 dark:text-emerald-400 text-xs font-medium"><Video className="w-3.5 h-3.5 mr-1"/> Assigned</span>
                        ) : (
                          <span className="flex items-center text-zinc-400 text-xs">Pending</span>
                        )}
                      </td>
                      <td className="text-right">
                        <button className="text-zinc-400 hover:text-zinc-900 dark:hover:text-white p-1 rounded hover:bg-zinc-100 dark:hover:bg-surface-800 transition-colors">
                          <MoreVertical className="w-4 h-4" />
                        </button>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </div>
        )}
        
        {activeTab !== 'matches' && (
          <div className="p-12 flex flex-col items-center justify-center text-zinc-500">
            <Trophy className="w-12 h-12 mb-3 text-zinc-300 dark:text-zinc-700" />
            <h2 className="text-lg font-medium text-zinc-900 dark:text-white mb-1">Select a League or Team to manage</h2>
            <p className="text-sm text-zinc-500 dark:text-zinc-400">Use the navigation tabs above to manage the sports hierarchy.</p>
          </div>
        )}
      </div>

      {/* Create Match Modal */}
      {showCreateModal && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60 backdrop-blur-sm">
          <div className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-2xl shadow-2xl w-full max-w-3xl overflow-hidden flex flex-col max-h-[90vh]">
            <div className="p-6 border-b border-zinc-200 dark:border-surface-800 flex justify-between items-center bg-zinc-50/50 dark:bg-surface-900/50">
              <h2 className="text-xl font-bold text-zinc-900 dark:text-white flex items-center gap-2">
                <Trophy className="w-5 h-5 text-zinc-900 dark:text-white"/> Create New Match
              </h2>
              <button onClick={() => setShowCreateModal(false)} className="text-zinc-400 hover:text-zinc-900 dark:hover:text-white text-2xl font-light">&times;</button>
            </div>
            
            <div className="p-6 overflow-y-auto">
              <div className="grid grid-cols-2 gap-6">
                
                <div className="space-y-4">
                  <h3 className="text-base font-semibold text-zinc-900 dark:text-white border-b border-zinc-200 dark:border-surface-800 pb-2">Teams & League</h3>
                  <div>
                    <label className="label">League / Tournament</label>
                    <select className="input-field">
                      <option>Premier League</option>
                      <option>Champions League</option>
                      <option>NBA</option>
                    </select>
                  </div>
                  <div className="flex items-center space-x-4">
                    <div className="flex-1">
                      <label className="label">Home Team</label>
                      <select className="input-field">
                        <option>Liverpool</option>
                        <option>Arsenal</option>
                      </select>
                    </div>
                    <span className="text-zinc-400 font-bold mt-5 text-xs">VS</span>
                    <div className="flex-1">
                      <label className="label">Away Team</label>
                      <select className="input-field">
                        <option>Chelsea</option>
                        <option>Man City</option>
                      </select>
                    </div>
                  </div>
                </div>

                <div className="space-y-4">
                  <h3 className="text-base font-semibold text-zinc-900 dark:text-white border-b border-zinc-200 dark:border-surface-800 pb-2">Scheduling</h3>
                  <div>
                    <label className="label">Date & Time (UTC)</label>
                    <input type="datetime-local" className="input-field" />
                  </div>
                  <div>
                    <label className="label">Venue</label>
                    <select className="input-field">
                      <option>Anfield</option>
                      <option>Stamford Bridge</option>
                      <option>Wembley Stadium</option>
                    </select>
                  </div>
                </div>

                <div className="col-span-2 space-y-4 mt-2">
                  <h3 className="text-base font-semibold text-zinc-900 dark:text-white border-b border-zinc-200 dark:border-surface-800 pb-2">Broadcasting & Marketing</h3>
                  <div>
                    <label className="label">Primary Stream URL (M3U8)</label>
                    <input type="text" placeholder="https://stream.provider.com/live/match_123.m3u8" className="input-field" />
                  </div>
                  <div>
                    <label className="label">Match Banner Graphic (16:9)</label>
                    <div className="border-2 border-dashed border-zinc-300 dark:border-surface-700 rounded-lg p-6 flex flex-col items-center justify-center text-zinc-500 hover:bg-zinc-50 dark:hover:bg-surface-800/50 hover:border-zinc-400 transition-colors cursor-pointer">
                      <Video className="w-6 h-6 mb-2 text-zinc-400" />
                      <span className="text-xs">Drag and drop image or click to browse</span>
                    </div>
                  </div>
                  <div>
                    <label className="label">Sponsor / Advertisement Override</label>
                    <select className="input-field">
                      <option>Global Defaults</option>
                      <option>Nike Campaign 2026</option>
                      <option>Heineken Champions League</option>
                    </select>
                  </div>
                </div>

              </div>
            </div>
            
            <div className="p-6 border-t border-zinc-200 dark:border-surface-800 bg-zinc-50/50 dark:bg-surface-900/50 flex justify-end space-x-3">
              <button onClick={() => setShowCreateModal(false)} className="btn-ghost">Cancel</button>
              <button onClick={() => setShowCreateModal(false)} className="btn-primary">Schedule & Publish</button>
            </div>
          </div>
        </div>
      )}
    </div>
  )
}
