import React, { useState } from 'react'
import { Gamepad2, BrainCircuit, Trophy, Star, Sparkles, Plus, Settings, BarChart3, Users, Zap, Search, ShieldCheck, Flame, ShieldAlert, History } from 'lucide-react'

// Mock Data
const MOCK_QUIZZES = [
  { id: 1, title: 'Harry Potter: Sorcerer\'s Stone', generated: 250, type: 'Mixed', status: 'Published' },
  { id: 2, title: 'Marvel Cinematic Universe', generated: 120, type: 'Character Quiz', status: 'Draft' },
  { id: 3, title: 'Inception', generated: 50, type: 'Scene Analysis', status: 'Reviewing' },
]

export default function GamificationCMS() {
  const [activeTab, setActiveTab] = useState('quizzes')
  const [showAiModal, setShowAiModal] = useState(false)
  const [isGenerating, setIsGenerating] = useState(false)

  const handleGenerate = () => {
    setIsGenerating(true)
    setTimeout(() => {
      setIsGenerating(false)
      setShowAiModal(false)
      // In a real app, this would refresh the list or show the review screen
    }, 2000)
  }

  return (
    <div className="space-y-6">
      <div className="flex justify-between items-center">
        <div>
          <h1 className="text-3xl font-bold text-white tracking-tight flex items-center gap-3">
            <Gamepad2 className="text-purple-500 w-8 h-8" />
            Gamification & Intelligence
          </h1>
          <p className="text-zinc-400 mt-1">Manage quizzes, economy, AI generation, and global leaderboards.</p>
        </div>
        <button 
          onClick={() => setShowAiModal(true)}
          className="bg-purple-600 hover:bg-purple-700 text-white px-4 py-2 rounded-lg font-medium flex items-center transition-colors"
        >
          <BrainCircuit className="w-5 h-5 mr-2" />
          Generate AI Quiz
        </button>
      </div>

      {/* Tabs */}
      <div className="flex space-x-1 bg-zinc-900/50 p-1 rounded-xl border border-zinc-800/50 overflow-x-auto">
        {[
          { id: 'economy', icon: Flame, label: 'Smart Streak Engine' },
          { id: 'quizzes', icon: BrainCircuit, label: 'Quiz Engine' },
          { id: 'leaderboards', icon: Trophy, label: 'Leaderboards' },
          { id: 'challenges', icon: Zap, label: 'Challenges' },
          { id: 'analytics', icon: BarChart3, label: 'AI Analytics' },
        ].map((tab) => (
          <button
            key={tab.id}
            onClick={() => setActiveTab(tab.id)}
            className={`flex-1 flex items-center justify-center space-x-2 py-2.5 px-4 rounded-lg font-medium transition-all whitespace-nowrap ${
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
      <div className="bg-zinc-900 border border-zinc-800 rounded-xl overflow-hidden min-h-[500px]">
        
        {/* QUIZ ENGINE */}
        {activeTab === 'quizzes' && (
          <div>
            <div className="p-4 border-b border-zinc-800 flex justify-between items-center bg-zinc-900/50">
              <div className="relative w-64">
                <Search className="w-5 h-5 absolute left-3 top-1/2 -translate-y-1/2 text-zinc-500" />
                <input 
                  type="text" 
                  placeholder="Search generated quizzes..." 
                  className="w-full bg-zinc-950 border border-zinc-800 rounded-lg pl-10 pr-4 py-2 text-white focus:outline-none focus:border-purple-500 transition-colors"
                />
              </div>
            </div>
            
            <table className="w-full text-left">
              <thead className="bg-zinc-950/50 text-zinc-400 text-sm">
                <tr>
                  <th className="px-6 py-4 font-medium">Movie/Show Target</th>
                  <th className="px-6 py-4 font-medium">Type</th>
                  <th className="px-6 py-4 font-medium">Questions Generated</th>
                  <th className="px-6 py-4 font-medium">Difficulty Spread</th>
                  <th className="px-6 py-4 font-medium">Status</th>
                  <th className="px-6 py-4"></th>
                </tr>
              </thead>
              <tbody className="divide-y divide-zinc-800/50">
                {MOCK_QUIZZES.map((quiz) => (
                  <tr key={quiz.id} className="hover:bg-zinc-800/20 transition-colors">
                    <td className="px-6 py-4">
                      <span className="font-bold text-white">{quiz.title}</span>
                    </td>
                    <td className="px-6 py-4 text-zinc-300">{quiz.type}</td>
                    <td className="px-6 py-4 text-purple-400 font-bold">{quiz.generated}</td>
                    <td className="px-6 py-4 text-zinc-400 text-sm">
                      E: 40% | M: 30% | H: 20% | X: 10%
                    </td>
                    <td className="px-6 py-4">
                      <span className={`px-2.5 py-1 rounded-full text-xs font-medium ${
                        quiz.status === 'Published' ? 'bg-emerald-500/10 text-emerald-400' : 
                        quiz.status === 'Reviewing' ? 'bg-amber-500/10 text-amber-400' : 'bg-zinc-800 text-zinc-400'
                      }`}>
                        {quiz.status}
                      </span>
                    </td>
                    <td className="px-6 py-4 text-right">
                      <button className="text-purple-400 hover:text-purple-300 text-sm font-medium mr-4">Review</button>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}

        {/* ECONOMY & LEVELS */}
        {activeTab === 'economy' && (
          <div className="p-8 space-y-8 animate-in">
            <div className="flex justify-between items-center border-b border-zinc-800 pb-4">
              <h3 className="text-xl font-bold text-white flex items-center gap-2"><Flame className="text-orange-500"/> Smart Streak & Economy Engine</h3>
              <div className="flex items-center gap-2 text-emerald-400 bg-emerald-500/10 px-3 py-1 rounded-full text-sm font-bold">
                <ShieldCheck size={16} /> AI Anti-Cheat Active
              </div>
            </div>

            {/* Live Anti-Cheat Ledger */}
            <div className="bg-zinc-950 border border-zinc-800 rounded-xl p-6">
              <h4 className="text-white font-bold mb-4 flex items-center gap-2"><History size={18} className="text-zinc-400"/> Live XP Transaction Ledger (Redis)</h4>
              <div className="space-y-3">
                <div className="flex justify-between items-center text-sm p-2 hover:bg-zinc-900 rounded">
                  <span className="text-zinc-400">User_8921 watched <strong className="text-white">Deadpool & Wolverine</strong> (100% completion)</span>
                  <span className="text-emerald-400 font-bold">+50 XP</span>
                </div>
                <div className="flex justify-between items-center text-sm p-2 hover:bg-zinc-900 rounded border border-red-500/20 bg-red-500/5">
                  <span className="text-zinc-400">User_1241 submitted 50 ratings in 2 seconds <strong className="text-red-400">(Spam Detected)</strong></span>
                  <span className="text-red-500 font-bold">0 XP (Blocked by AI)</span>
                </div>
                <div className="flex justify-between items-center text-sm p-2 hover:bg-zinc-900 rounded">
                  <span className="text-zinc-400">User_Sarah completed <strong className="text-white">Daily Streak (Day 15)</strong></span>
                  <span className="text-emerald-400 font-bold">+200 XP (x1.5 Multiplier)</span>
                </div>
              </div>
            </div>

            {/* Level Progression Formula */}
            <div>
              <h3 className="text-xl font-bold text-white mb-4">Level Progression Formula (Levels 1 - 100)</h3>
              <div className="bg-zinc-950 border border-zinc-800 p-6 rounded-lg">
                <label className="block text-sm font-medium text-zinc-400 mb-2">XP Scaling Algorithm</label>
                <select className="w-full bg-zinc-900 border border-zinc-700 rounded-lg px-4 py-2 text-white focus:border-orange-500">
                  <option>Exponential Growth (Default)</option>
                  <option>Linear Scaling (Flat 1000 XP per level)</option>
                  <option>Logarithmic (Easier late-game progression)</option>
                </select>
              </div>
            </div>

            {/* Badge Rarity Configuration */}
            <div>
              <h3 className="text-xl font-bold text-white mb-4 flex items-center gap-2"><Star className="text-yellow-500"/> Achievement Rarity Tiers</h3>
              <div className="grid grid-cols-4 gap-4">
                <div className="bg-zinc-950 border border-zinc-800 p-4 rounded-lg flex flex-col items-center">
                  <div className="w-12 h-12 rounded-full bg-zinc-800 flex items-center justify-center mb-2 text-zinc-400">C</div>
                  <span className="text-white font-bold">COMMON</span>
                  <span className="text-zinc-500 text-xs">Unlock Rate: 60%</span>
                </div>
                <div className="bg-zinc-950 border border-blue-500/30 p-4 rounded-lg flex flex-col items-center shadow-[0_0_15px_rgba(59,130,246,0.1)]">
                  <div className="w-12 h-12 rounded-full bg-blue-500/20 flex items-center justify-center mb-2 text-blue-400 font-bold">R</div>
                  <span className="text-blue-400 font-bold">RARE</span>
                  <span className="text-zinc-500 text-xs">Unlock Rate: 20%</span>
                </div>
                <div className="bg-zinc-950 border border-purple-500/40 p-4 rounded-lg flex flex-col items-center shadow-[0_0_15px_rgba(168,85,247,0.15)]">
                  <div className="w-12 h-12 rounded-full bg-purple-500/20 flex items-center justify-center mb-2 text-purple-400 font-bold">E</div>
                  <span className="text-purple-400 font-bold">EPIC</span>
                  <span className="text-zinc-500 text-xs">Unlock Rate: 5%</span>
                </div>
                <div className="bg-zinc-950 border border-yellow-500/50 p-4 rounded-lg flex flex-col items-center shadow-[0_0_20px_rgba(234,179,8,0.2)]">
                  <div className="w-12 h-12 rounded-full bg-yellow-500/20 flex items-center justify-center mb-2 text-yellow-500 font-bold">L</div>
                  <span className="text-yellow-500 font-bold">LEGENDARY</span>
                  <span className="text-zinc-500 text-xs">Unlock Rate: &lt;1%</span>
                </div>
              </div>
            </div>
          </div>
        )}

        {/* AI ANALYTICS */}
        {activeTab === 'analytics' && (
          <div className="p-8">
             <div className="bg-gradient-to-r from-purple-500/20 to-blue-600/20 border border-purple-500/30 rounded-xl p-6 relative overflow-hidden mb-8">
              <div className="absolute top-0 right-0 p-4 opacity-20"><BrainCircuit size={64} className="text-purple-400" /></div>
              <h3 className="text-lg font-bold text-white flex items-center gap-2 mb-3">
                <Sparkles className="text-purple-400" size={20} /> AI Quiz Intelligence
              </h3>
              <div className="space-y-2 relative z-10">
                <p className="text-purple-100"><strong className="text-white">Most Difficult Quiz:</strong> Inception (Scene Analysis) - 42% average accuracy</p>
                <p className="text-purple-100"><strong className="text-white">Player Drop-off:</strong> High abandon rate detected on "Horror Trivia" (Hard difficulty).</p>
                <p className="text-purple-100"><strong className="text-white">Average Answer Time:</strong> 8 Seconds globally.</p>
              </div>
            </div>
          </div>
        )}

        {/* Placeholders for others */}
        {['challenges', 'leaderboards'].includes(activeTab) && (
          <div className="p-12 flex flex-col items-center justify-center text-zinc-500 h-full">
            <Trophy className="w-16 h-16 mb-4 text-zinc-700" />
            <h2 className="text-xl font-medium text-white mb-2">Module Initializing...</h2>
            <p>Connects to Redis leaderboard streams.</p>
          </div>
        )}

      </div>

      {/* AI Quiz Generator Modal */}
      {showAiModal && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60 backdrop-blur-sm">
          <div className="bg-zinc-900 border border-zinc-800 rounded-2xl shadow-2xl w-full max-w-2xl overflow-hidden">
            <div className="p-6 border-b border-zinc-800 flex justify-between items-center bg-zinc-950/50">
              <h2 className="text-2xl font-bold text-white flex items-center"><BrainCircuit className="w-6 h-6 mr-3 text-purple-500"/> AI Quiz Generator</h2>
              <button onClick={() => setShowAiModal(false)} className="text-zinc-400 hover:text-white text-2xl font-light">&times;</button>
            </div>
            
            <div className="p-6 space-y-6">
              {!isGenerating ? (
                <>
                  <div>
                    <label className="block text-sm font-medium text-zinc-400 mb-1">Target Movie / Collection</label>
                    <select className="w-full bg-zinc-950 border border-zinc-800 rounded-lg px-4 py-3 text-white focus:outline-none focus:border-purple-500">
                      <option>Harry Potter and the Sorcerer's Stone (2001)</option>
                      <option>The Dark Knight (2008)</option>
                      <option>Marvel Cinematic Universe (Collection)</option>
                    </select>
                  </div>

                  <div>
                    <label className="block text-sm font-medium text-zinc-400 mb-2">Generation Sources</label>
                    <div className="grid grid-cols-2 gap-3">
                      {['Movie Script', 'Subtitles/SRT', 'Metadata & Cast', 'Scene Analysis (Vision)'].map(s => (
                        <label key={s} className="flex items-center gap-2 p-3 bg-zinc-950 border border-zinc-800 rounded-lg cursor-pointer hover:border-zinc-700">
                          <input type="checkbox" defaultChecked className="rounded border-zinc-700 text-purple-500 focus:ring-purple-500 bg-zinc-900" />
                          <span className="text-sm text-zinc-300">{s}</span>
                        </label>
                      ))}
                    </div>
                  </div>

                  <div>
                    <label className="block text-sm font-medium text-zinc-400 mb-2">Quantity & Difficulty Distribution</label>
                    <div className="grid grid-cols-4 gap-2">
                      <div className="bg-emerald-500/10 p-3 rounded-lg text-center border border-emerald-500/20">
                        <div className="text-emerald-400 text-xs font-bold mb-1">EASY</div>
                        <input type="number" defaultValue={100} className="w-full bg-transparent text-white text-center font-bold text-xl focus:outline-none" />
                      </div>
                      <div className="bg-blue-500/10 p-3 rounded-lg text-center border border-blue-500/20">
                        <div className="text-blue-400 text-xs font-bold mb-1">MEDIUM</div>
                        <input type="number" defaultValue={80} className="w-full bg-transparent text-white text-center font-bold text-xl focus:outline-none" />
                      </div>
                      <div className="bg-amber-500/10 p-3 rounded-lg text-center border border-amber-500/20">
                        <div className="text-amber-400 text-xs font-bold mb-1">HARD</div>
                        <input type="number" defaultValue={50} className="w-full bg-transparent text-white text-center font-bold text-xl focus:outline-none" />
                      </div>
                      <div className="bg-red-500/10 p-3 rounded-lg text-center border border-red-500/20">
                        <div className="text-red-400 text-xs font-bold mb-1">EXPERT</div>
                        <input type="number" defaultValue={20} className="w-full bg-transparent text-white text-center font-bold text-xl focus:outline-none" />
                      </div>
                    </div>
                  </div>
                </>
              ) : (
                <div className="py-12 flex flex-col items-center justify-center space-y-6">
                  <div className="w-16 h-16 border-4 border-purple-500/30 border-t-purple-500 rounded-full animate-spin"></div>
                  <div className="text-center">
                    <h3 className="text-xl font-bold text-white mb-2">Analyzing Script & Subtitles...</h3>
                    <p className="text-zinc-400">Gemini is generating 250 unique trivia questions.</p>
                  </div>
                </div>
              )}
            </div>
            
            {!isGenerating && (
              <div className="p-6 border-t border-zinc-800 bg-zinc-950/50 flex justify-between items-center">
                <div className="flex items-center gap-2 text-zinc-400 text-sm">
                  <ShieldCheck size={16} className="text-emerald-500" /> Auto-Review enabled
                </div>
                <div className="space-x-4">
                  <button onClick={() => setShowAiModal(false)} className="px-6 py-2 rounded-lg font-medium text-zinc-400 hover:text-white hover:bg-zinc-800 transition-colors">Cancel</button>
                  <button onClick={handleGenerate} className="px-6 py-2 rounded-lg font-medium bg-purple-600 hover:bg-purple-700 text-white transition-colors flex items-center">
                    <Sparkles size={16} className="mr-2" /> Start Generation
                  </button>
                </div>
              </div>
            )}
          </div>
        </div>
      )}
    </div>
  )
}
