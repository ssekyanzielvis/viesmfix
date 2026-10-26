import { useState } from 'react'
import { Gamepad2, BrainCircuit, Trophy, Star, Sparkles, Settings, BarChart3, Search, ShieldCheck, Flame, History } from 'lucide-react'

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
    }, 2000)
  }

  return (
    <div className="space-y-6">
      <div className="flex justify-between items-center">
        <div>
          <h1 className="text-2xl md:text-3xl font-bold text-zinc-900 dark:text-white tracking-tight flex items-center gap-3">
            <Gamepad2 className="text-zinc-900 dark:text-white w-7 h-7" />
            Gamification & Intelligence
          </h1>
          <p className="text-zinc-500 dark:text-zinc-400 mt-1 text-sm">Manage quizzes, economy, AI generation, and global leaderboards.</p>
        </div>
        <button 
          onClick={() => setShowAiModal(true)}
          className="btn-primary"
        >
          <BrainCircuit className="w-4 h-4" />
          <span>Generate AI Quiz</span>
        </button>
      </div>

      {/* Tabs */}
      <div className="flex space-x-1 bg-zinc-100 dark:bg-surface-900/50 p-1 rounded-xl border border-zinc-200 dark:border-surface-800/50 overflow-x-auto">
        {[
          { id: 'economy', icon: Flame, label: 'Smart Streak Engine' },
          { id: 'quizzes', icon: BrainCircuit, label: 'Quiz Engine' },
          { id: 'leaderboards', icon: Trophy, label: 'Leaderboards' },
          { id: 'challenges', icon: Star, label: 'Challenges' },
          { id: 'analytics', icon: BarChart3, label: 'AI Analytics' },
        ].map((tab) => (
          <button
            key={tab.id}
            onClick={() => setActiveTab(tab.id)}
            className={`flex-1 flex items-center justify-center space-x-2 py-2 px-3 rounded-lg text-sm font-medium transition-all whitespace-nowrap ${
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
      <div className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-xl overflow-hidden shadow-sm min-h-[500px]">
        
        {/* QUIZ ENGINE */}
        {activeTab === 'quizzes' && (
          <div>
            <div className="p-4 border-b border-zinc-200 dark:border-surface-800 flex justify-between items-center bg-zinc-50/50 dark:bg-surface-900/50">
              <div className="relative w-64">
                <Search className="w-4 h-4 absolute left-3 top-1/2 -translate-y-1/2 text-zinc-400" />
                <input 
                  type="text" 
                  placeholder="Search generated quizzes..." 
                  className="input-field pl-9 py-1.5"
                />
              </div>
            </div>
            
            <div className="overflow-x-auto">
              <table className="data-table">
                <thead>
                  <tr>
                    <th>Movie/Show Target</th>
                    <th>Type</th>
                    <th>Questions Generated</th>
                    <th>Difficulty Spread</th>
                    <th>Status</th>
                    <th></th>
                  </tr>
                </thead>
                <tbody>
                  {MOCK_QUIZZES.map((quiz) => (
                    <tr key={quiz.id}>
                      <td>
                        <span className="font-semibold text-zinc-900 dark:text-white">{quiz.title}</span>
                      </td>
                      <td className="text-zinc-600 dark:text-zinc-300">{quiz.type}</td>
                      <td className="text-zinc-900 dark:text-white font-bold">{quiz.generated}</td>
                      <td className="text-zinc-500 dark:text-zinc-400 text-xs">
                        E: 40% | M: 30% | H: 20% | X: 10%
                      </td>
                      <td>
                        <span className={`badge ${
                          quiz.status === 'Published' ? 'badge-green' : 
                          quiz.status === 'Reviewing' ? 'badge-amber' : 'badge-neutral'
                        }`}>
                          {quiz.status}
                        </span>
                      </td>
                      <td className="text-right">
                        <button className="text-zinc-600 hover:text-zinc-950 dark:text-zinc-300 dark:hover:text-white text-xs font-semibold mr-4">Review</button>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </div>
        )}

        {/* ECONOMY & LEVELS */}
        {activeTab === 'economy' && (
          <div className="p-6 md:p-8 space-y-8 animate-fade-in">
            <div className="flex justify-between items-center border-b border-zinc-200 dark:border-surface-800 pb-4">
              <h3 className="text-lg font-bold text-zinc-900 dark:text-white flex items-center gap-2">
                <Flame className="text-zinc-900 dark:text-white" size={20}/> Smart Streak & Economy Engine
              </h3>
              <div className="flex items-center gap-1.5 text-zinc-700 dark:text-zinc-300 bg-zinc-100 dark:bg-surface-800 border border-zinc-200 dark:border-surface-700 px-3 py-1 rounded-full text-xs font-medium">
                <ShieldCheck size={14} /> AI Anti-Cheat Active
              </div>
            </div>

            {/* Live Anti-Cheat Ledger */}
            <div className="bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 rounded-xl p-6">
              <h4 className="text-zinc-900 dark:text-white font-semibold mb-4 flex items-center gap-2 text-sm">
                <History size={16} className="text-zinc-400"/> Live XP Transaction Ledger (Redis)
              </h4>
              <div className="space-y-3">
                <div className="flex justify-between items-center text-sm p-2.5 hover:bg-zinc-100 dark:hover:bg-zinc-900 rounded-lg transition-colors">
                  <span className="text-zinc-600 dark:text-zinc-400">User_8921 watched <strong className="text-zinc-900 dark:text-white font-medium">Deadpool & Wolverine</strong> (100% completion)</span>
                  <span className="text-zinc-900 dark:text-white font-semibold">+50 XP</span>
                </div>
                <div className="flex justify-between items-center text-sm p-2.5 rounded-lg border border-zinc-300 dark:border-zinc-800 bg-zinc-100 dark:bg-zinc-900/50">
                  <span className="text-zinc-600 dark:text-zinc-400">User_1241 submitted 50 ratings in 2 seconds <strong className="text-zinc-900 dark:text-white font-semibold">(Spam Detected)</strong></span>
                  <span className="text-zinc-600 dark:text-zinc-400 font-semibold">0 XP (Blocked by AI)</span>
                </div>
                <div className="flex justify-between items-center text-sm p-2.5 hover:bg-zinc-100 dark:hover:bg-zinc-900 rounded-lg transition-colors">
                  <span className="text-zinc-600 dark:text-zinc-400">User_Sarah completed <strong className="text-zinc-900 dark:text-white font-medium">Daily Streak (Day 15)</strong></span>
                  <span className="text-zinc-900 dark:text-white font-semibold">+200 XP (x1.5 Multiplier)</span>
                </div>
              </div>
            </div>

            {/* Level Progression Formula */}
            <div>
              <h3 className="text-base font-bold text-zinc-900 dark:text-white mb-3">Level Progression Formula (Levels 1 - 100)</h3>
              <div className="bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 p-5 rounded-xl">
                <label className="label">XP Scaling Algorithm</label>
                <select className="input-field">
                  <option>Exponential Growth (Default)</option>
                  <option>Linear Scaling (Flat 1000 XP per level)</option>
                  <option>Logarithmic (Easier late-game progression)</option>
                </select>
              </div>
            </div>

            {/* Badge Rarity Configuration */}
            <div>
              <h3 className="text-base font-bold text-zinc-900 dark:text-white mb-3 flex items-center gap-2">
                <Star className="text-zinc-900 dark:text-white" size={18}/> Achievement Rarity Tiers
              </h3>
              <div className="grid grid-cols-2 md:grid-cols-4 gap-4">
                <div className="bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 p-4 rounded-xl flex flex-col items-center">
                  <div className="w-10 h-10 rounded-full bg-zinc-200 dark:bg-zinc-800 flex items-center justify-center mb-2 text-zinc-700 dark:text-zinc-300 font-bold text-xs">C</div>
                  <span className="text-zinc-900 dark:text-white font-semibold text-sm">COMMON</span>
                  <span className="text-zinc-500 text-xs">Unlock Rate: 60%</span>
                </div>
                <div className="bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 p-4 rounded-xl flex flex-col items-center">
                  <div className="w-10 h-10 rounded-full bg-zinc-200 dark:bg-zinc-800 flex items-center justify-center mb-2 text-zinc-700 dark:text-zinc-300 font-bold text-xs">R</div>
                  <span className="text-zinc-900 dark:text-white font-semibold text-sm">RARE</span>
                  <span className="text-zinc-500 text-xs">Unlock Rate: 20%</span>
                </div>
                <div className="bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 p-4 rounded-xl flex flex-col items-center">
                  <div className="w-10 h-10 rounded-full bg-zinc-200 dark:bg-zinc-800 flex items-center justify-center mb-2 text-zinc-700 dark:text-zinc-300 font-bold text-xs">E</div>
                  <span className="text-zinc-900 dark:text-white font-semibold text-sm">EPIC</span>
                  <span className="text-zinc-500 text-xs">Unlock Rate: 5%</span>
                </div>
                <div className="bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 p-4 rounded-xl flex flex-col items-center">
                  <div className="w-10 h-10 rounded-full bg-zinc-900 text-white dark:bg-white dark:text-zinc-900 flex items-center justify-center mb-2 font-bold text-xs">L</div>
                  <span className="text-zinc-900 dark:text-white font-semibold text-sm">LEGENDARY</span>
                  <span className="text-zinc-500 text-xs">Unlock Rate: &lt;1%</span>
                </div>
              </div>
            </div>
          </div>
        )}

        {/* AI ANALYTICS */}
        {activeTab === 'analytics' && (
          <div className="p-6 md:p-8">
            {/* Clean Monochrome AI Quiz Intelligence */}
            <div className="bg-white dark:bg-zinc-900 border border-zinc-200 dark:border-zinc-800 rounded-xl p-6 relative overflow-hidden shadow-sm mb-8 transition-colors">
              <div className="absolute top-0 right-0 p-4 opacity-5 dark:opacity-10 pointer-events-none">
                <BrainCircuit size={64} className="text-zinc-900 dark:text-white" />
              </div>
              <h3 className="text-base font-bold text-zinc-900 dark:text-white flex items-center gap-2 mb-3">
                <Sparkles className="text-zinc-900 dark:text-white" size={18} /> AI Quiz Intelligence
              </h3>
              <div className="space-y-2 relative z-10 text-sm">
                <p className="text-zinc-600 dark:text-zinc-300">
                  <strong className="text-zinc-900 dark:text-white font-semibold">Most Difficult Quiz:</strong> Inception (Scene Analysis) - 42% average accuracy
                </p>
                <p className="text-zinc-600 dark:text-zinc-300">
                  <strong className="text-zinc-900 dark:text-white font-semibold">Player Drop-off:</strong> High abandon rate detected on "Horror Trivia" (Hard difficulty).
                </p>
                <p className="text-zinc-600 dark:text-zinc-300">
                  <strong className="text-zinc-900 dark:text-white font-semibold">Average Answer Time:</strong> 8 Seconds globally.
                </p>
              </div>
            </div>
          </div>
        )}

        {/* Placeholders for others */}
        {['challenges', 'leaderboards'].includes(activeTab) && (
          <div className="p-12 flex flex-col items-center justify-center text-zinc-500 h-full">
            <Trophy className="w-12 h-12 mb-3 text-zinc-300 dark:text-zinc-700" />
            <h2 className="text-lg font-medium text-zinc-900 dark:text-white mb-1">Module Initializing...</h2>
            <p className="text-sm text-zinc-500 dark:text-zinc-400">Connects to Redis leaderboard streams.</p>
          </div>
        )}

      </div>

      {/* AI Quiz Generator Modal */}
      {showAiModal && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60 backdrop-blur-sm">
          <div className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-2xl shadow-2xl w-full max-w-2xl overflow-hidden">
            <div className="p-6 border-b border-zinc-200 dark:border-surface-800 flex justify-between items-center bg-zinc-50/50 dark:bg-surface-900/50">
              <h2 className="text-xl font-bold text-zinc-900 dark:text-white flex items-center gap-2">
                <BrainCircuit className="w-5 h-5 text-zinc-900 dark:text-white"/> AI Quiz Generator
              </h2>
              <button onClick={() => setShowAiModal(false)} className="text-zinc-400 hover:text-zinc-900 dark:hover:text-white text-2xl font-light">&times;</button>
            </div>
            
            <div className="p-6 space-y-6">
              {!isGenerating ? (
                <>
                  <div>
                    <label className="label">Target Movie / Collection</label>
                    <select className="input-field">
                      <option>Harry Potter and the Sorcerer's Stone (2001)</option>
                      <option>The Dark Knight (2008)</option>
                      <option>Marvel Cinematic Universe (Collection)</option>
                    </select>
                  </div>

                  <div>
                    <label className="label">Generation Sources</label>
                    <div className="grid grid-cols-2 gap-3">
                      {['Movie Script', 'Subtitles/SRT', 'Metadata & Cast', 'Scene Analysis (Vision)'].map(s => (
                        <label key={s} className="flex items-center gap-2 p-3 bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-surface-800 rounded-lg cursor-pointer hover:border-zinc-400 transition-colors">
                          <input type="checkbox" defaultChecked className="rounded border-zinc-300 dark:border-zinc-700 text-zinc-900 dark:text-white focus:ring-zinc-900 dark:focus:ring-white bg-white dark:bg-zinc-900" />
                          <span className="text-sm text-zinc-700 dark:text-zinc-300">{s}</span>
                        </label>
                      ))}
                    </div>
                  </div>

                  <div>
                    <label className="label">Quantity & Difficulty Distribution</label>
                    <div className="grid grid-cols-4 gap-2">
                      <div className="bg-zinc-100 dark:bg-zinc-800/50 p-3 rounded-lg text-center border border-zinc-200 dark:border-zinc-700">
                        <div className="text-zinc-600 dark:text-zinc-400 text-xs font-bold mb-1">EASY</div>
                        <input type="number" defaultValue={100} className="w-full bg-transparent text-zinc-900 dark:text-white text-center font-bold text-lg focus:outline-none" />
                      </div>
                      <div className="bg-zinc-100 dark:bg-zinc-800/50 p-3 rounded-lg text-center border border-zinc-200 dark:border-zinc-700">
                        <div className="text-zinc-600 dark:text-zinc-400 text-xs font-bold mb-1">MEDIUM</div>
                        <input type="number" defaultValue={80} className="w-full bg-transparent text-zinc-900 dark:text-white text-center font-bold text-lg focus:outline-none" />
                      </div>
                      <div className="bg-zinc-100 dark:bg-zinc-800/50 p-3 rounded-lg text-center border border-zinc-200 dark:border-zinc-700">
                        <div className="text-zinc-600 dark:text-zinc-400 text-xs font-bold mb-1">HARD</div>
                        <input type="number" defaultValue={50} className="w-full bg-transparent text-zinc-900 dark:text-white text-center font-bold text-lg focus:outline-none" />
                      </div>
                      <div className="bg-zinc-100 dark:bg-zinc-800/50 p-3 rounded-lg text-center border border-zinc-200 dark:border-zinc-700">
                        <div className="text-zinc-600 dark:text-zinc-400 text-xs font-bold mb-1">EXPERT</div>
                        <input type="number" defaultValue={20} className="w-full bg-transparent text-zinc-900 dark:text-white text-center font-bold text-lg focus:outline-none" />
                      </div>
                    </div>
                  </div>
                </>
              ) : (
                <div className="py-12 flex flex-col items-center justify-center space-y-4">
                  <div className="w-12 h-12 border-3 border-zinc-300 dark:border-zinc-700 border-t-zinc-900 dark:border-t-white rounded-full animate-spin"></div>
                  <div className="text-center">
                    <h3 className="text-base font-bold text-zinc-900 dark:text-white mb-1">Analyzing Script & Subtitles...</h3>
                    <p className="text-xs text-zinc-500 dark:text-zinc-400">AI is generating 250 unique trivia questions.</p>
                  </div>
                </div>
              )}
            </div>
            
            {!isGenerating && (
              <div className="p-6 border-t border-zinc-200 dark:border-surface-800 bg-zinc-50/50 dark:bg-surface-900/50 flex justify-between items-center">
                <div className="flex items-center gap-1.5 text-zinc-600 dark:text-zinc-400 text-xs">
                  <ShieldCheck size={14} className="text-emerald-500" /> Auto-Review enabled
                </div>
                <div className="space-x-3">
                  <button onClick={() => setShowAiModal(false)} className="btn-ghost">Cancel</button>
                  <button onClick={handleGenerate} className="btn-primary">
                    <Sparkles size={14} /> Start Generation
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
