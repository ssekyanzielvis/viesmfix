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
          <h1 className="text-3xl font-bold text-white tracking-tight">Sports CMS</h1>
          <p className="text-zinc-400 mt-1">Manage leagues, matches, teams, and live broadcasts.</p>
        </div>
        <button 
          onClick={() => setShowCreateModal(true)}
          className="bg-rose-500 hover:bg-rose-600 text-white px-4 py-2 rounded-lg font-medium flex items-center transition-colors"
        >
          <Plus className="w-5 h-5 mr-2" />
          Create Match
        </button>
      </div>

      {/* Tabs */}
      <div className="flex space-x-1 bg-zinc-900/50 p-1 rounded-xl border border-zinc-800/50">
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
            className={`flex-1 flex items-center justify-center space-x-2 py-2.5 px-4 rounded-lg font-medium transition-all ${
              activeTab === tab.id 
                ? 'bg-zinc-800 text-white shadow-sm' 
                : 'text-zinc-400 hover:text-white hover:bg-zinc-800/50'
            }`}
          >
            <tab.icon className="w-4 h-4" />
            <span>{tab.label}</span>
          </button>
        ))}
      </div>

      {/* Content Area */}
      <div className="bg-zinc-900 border border-zinc-800 rounded-xl overflow-hidden">
        {activeTab === 'matches' && (
          <div>
            <div className="p-4 border-b border-zinc-800 flex justify-between items-center bg-zinc-900/50">
              <div className="relative w-64">
                <Search className="w-5 h-5 absolute left-3 top-1/2 -translate-y-1/2 text-zinc-500" />
                <input 
                  type="text" 
                  placeholder="Search matches..." 
                  className="w-full bg-zinc-950 border border-zinc-800 rounded-lg pl-10 pr-4 py-2 text-white focus:outline-none focus:border-rose-500 transition-colors"
                />
              </div>
              <div className="flex space-x-2">
                <button className="p-2 bg-zinc-800 hover:bg-zinc-700 rounded-lg text-zinc-400 transition-colors"><Settings className="w-5 h-5" /></button>
              </div>
            </div>
            
            <table className="w-full text-left">
              <thead className="bg-zinc-950/50 text-zinc-400 text-sm">
                <tr>
                  <th className="px-6 py-4 font-medium">Matchup</th>
                  <th className="px-6 py-4 font-medium">League</th>
                  <th className="px-6 py-4 font-medium">Date & Time</th>
                  <th className="px-6 py-4 font-medium">Venue</th>
                  <th className="px-6 py-4 font-medium">Status</th>
                  <th className="px-6 py-4 font-medium">Stream</th>
                  <th className="px-6 py-4"></th>
                </tr>
              </thead>
              <tbody className="divide-y divide-zinc-800/50">
                {MOCK_MATCHES.map((match) => (
                  <tr key={match.id} className="hover:bg-zinc-800/20 transition-colors">
                    <td className="px-6 py-4">
                      <div className="flex items-center space-x-3">
                        <div className="w-8 h-8 rounded-full bg-zinc-800 flex items-center justify-center text-xs font-bold text-zinc-300">
                          {match.home.substring(0,3).toUpperCase()}
                        </div>
                        <span className="text-zinc-500 font-bold">VS</span>
                        <div className="w-8 h-8 rounded-full bg-zinc-800 flex items-center justify-center text-xs font-bold text-zinc-300">
                          {match.away.substring(0,3).toUpperCase()}
                        </div>
                        <span className="font-medium text-white ml-2">{match.home} vs {match.away}</span>
                      </div>
                    </td>
                    <td className="px-6 py-4 text-zinc-300">{match.league}</td>
                    <td className="px-6 py-4 text-zinc-300">{match.date}</td>
                    <td className="px-6 py-4 text-zinc-400">{match.venue}</td>
                    <td className="px-6 py-4">
                      <span className={`px-2.5 py-1 rounded-full text-xs font-medium ${
                        match.status === 'Scheduled' ? 'bg-emerald-500/10 text-emerald-400' : 'bg-amber-500/10 text-amber-400'
                      }`}>
                        {match.status}
                      </span>
                    </td>
                    <td className="px-6 py-4">
                      {match.streamAssigned ? (
                        <span className="flex items-center text-emerald-400 text-sm"><Video className="w-4 h-4 mr-1"/> Assigned</span>
                      ) : (
                        <span className="flex items-center text-zinc-500 text-sm">Pending</span>
                      )}
                    </td>
                    <td className="px-6 py-4 text-right">
                      <button className="text-zinc-400 hover:text-white p-1 rounded hover:bg-zinc-800 transition-colors">
                        <MoreVertical className="w-5 h-5" />
                      </button>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
        
        {activeTab !== 'matches' && (
          <div className="p-12 flex flex-col items-center justify-center text-zinc-500">
            <Trophy className="w-16 h-16 mb-4 text-zinc-700" />
            <h2 className="text-xl font-medium text-white mb-2">Select a League or Team to manage</h2>
            <p>Use the navigation tabs above to manage the sports hierarchy.</p>
          </div>
        )}
      </div>

      {/* Create Match Modal */}
      {showCreateModal && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60 backdrop-blur-sm">
          <div className="bg-zinc-900 border border-zinc-800 rounded-2xl shadow-2xl w-full max-w-3xl overflow-hidden flex flex-col max-h-[90vh]">
            <div className="p-6 border-b border-zinc-800 flex justify-between items-center bg-zinc-950/50">
              <h2 className="text-2xl font-bold text-white flex items-center"><Trophy className="w-6 h-6 mr-3 text-rose-500"/> Create New Match</h2>
              <button onClick={() => setShowCreateModal(false)} className="text-zinc-400 hover:text-white text-2xl font-light">&times;</button>
            </div>
            
            <div className="p-6 overflow-y-auto">
              <div className="grid grid-cols-2 gap-6">
                
                <div className="space-y-4">
                  <h3 className="text-lg font-medium text-white border-b border-zinc-800 pb-2">Teams & League</h3>
                  <div>
                    <label className="block text-sm font-medium text-zinc-400 mb-1">League / Tournament</label>
                    <select className="w-full bg-zinc-950 border border-zinc-800 rounded-lg px-4 py-2 text-white focus:outline-none focus:border-rose-500 transition-colors">
                      <option>Premier League</option>
                      <option>Champions League</option>
                      <option>NBA</option>
                    </select>
                  </div>
                  <div className="flex items-center space-x-4">
                    <div className="flex-1">
                      <label className="block text-sm font-medium text-zinc-400 mb-1">Home Team</label>
                      <select className="w-full bg-zinc-950 border border-zinc-800 rounded-lg px-4 py-2 text-white focus:outline-none focus:border-rose-500">
                        <option>Liverpool</option>
                        <option>Arsenal</option>
                      </select>
                    </div>
                    <span className="text-zinc-500 font-bold mt-6">VS</span>
                    <div className="flex-1">
                      <label className="block text-sm font-medium text-zinc-400 mb-1">Away Team</label>
                      <select className="w-full bg-zinc-950 border border-zinc-800 rounded-lg px-4 py-2 text-white focus:outline-none focus:border-rose-500">
                        <option>Chelsea</option>
                        <option>Man City</option>
                      </select>
                    </div>
                  </div>
                </div>

                <div className="space-y-4">
                  <h3 className="text-lg font-medium text-white border-b border-zinc-800 pb-2">Scheduling</h3>
                  <div>
                    <label className="block text-sm font-medium text-zinc-400 mb-1">Date & Time (UTC)</label>
                    <input type="datetime-local" className="w-full bg-zinc-950 border border-zinc-800 rounded-lg px-4 py-2 text-white focus:outline-none focus:border-rose-500" />
                  </div>
                  <div>
                    <label className="block text-sm font-medium text-zinc-400 mb-1">Venue</label>
                    <select className="w-full bg-zinc-950 border border-zinc-800 rounded-lg px-4 py-2 text-white focus:outline-none focus:border-rose-500">
                      <option>Anfield</option>
                      <option>Stamford Bridge</option>
                      <option>Wembley Stadium</option>
                    </select>
                  </div>
                </div>

                <div className="col-span-2 space-y-4 mt-2">
                  <h3 className="text-lg font-medium text-white border-b border-zinc-800 pb-2">Broadcasting & Marketing</h3>
                  <div>
                    <label className="block text-sm font-medium text-zinc-400 mb-1">Primary Stream URL (M3U8)</label>
                    <input type="text" placeholder="https://stream.provider.com/live/match_123.m3u8" className="w-full bg-zinc-950 border border-zinc-800 rounded-lg px-4 py-2 text-white focus:outline-none focus:border-rose-500" />
                  </div>
                  <div>
                    <label className="block text-sm font-medium text-zinc-400 mb-1">Match Banner Graphic (16:9)</label>
                    <div className="border-2 border-dashed border-zinc-700 rounded-lg p-8 flex flex-col items-center justify-center text-zinc-500 hover:bg-zinc-800/50 hover:border-zinc-500 transition-colors cursor-pointer">
                      <Video className="w-8 h-8 mb-2" />
                      <span>Drag and drop image or click to browse</span>
                    </div>
                  </div>
                  <div>
                    <label className="block text-sm font-medium text-zinc-400 mb-1">Sponsor / Advertisement Override</label>
                    <select className="w-full bg-zinc-950 border border-zinc-800 rounded-lg px-4 py-2 text-white focus:outline-none focus:border-rose-500">
                      <option>Global Defaults</option>
                      <option>Nike Campaign 2026</option>
                      <option>Heineken Champions League</option>
                    </select>
                  </div>
                </div>

              </div>
            </div>
            
            <div className="p-6 border-t border-zinc-800 bg-zinc-950/50 flex justify-end space-x-4">
              <button onClick={() => setShowCreateModal(false)} className="px-6 py-2 rounded-lg font-medium text-zinc-400 hover:text-white hover:bg-zinc-800 transition-colors">Cancel</button>
              <button onClick={() => setShowCreateModal(false)} className="px-6 py-2 rounded-lg font-medium bg-rose-500 hover:bg-rose-600 text-white transition-colors">Schedule & Publish</button>
            </div>
          </div>
        </div>
      )}
    </div>
  )
}
