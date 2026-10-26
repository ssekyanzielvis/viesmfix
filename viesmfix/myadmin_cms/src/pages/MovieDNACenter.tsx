import { useState } from 'react'
import { Dna, Fingerprint, Network, TrendingUp, Users, HeartPulse, BrainCircuit, Activity } from 'lucide-react'

export default function MovieDNACenter() {
  const [activeTab, setActiveTab] = useState('demographics')

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex justify-between items-center">
        <div>
          <h1 className="text-2xl md:text-3xl font-bold text-zinc-900 dark:text-white tracking-tight flex items-center gap-3">
            <Dna className="text-zinc-900 dark:text-white w-7 h-7" />
            Movie DNA & Intelligence Engine
          </h1>
          <p className="text-zinc-500 dark:text-zinc-400 mt-1 text-sm">Configure personality clustering models and monitor macro audience taste shifts.</p>
        </div>
        <button className="btn-primary">
          <BrainCircuit className="w-4 h-4" />
          <span>Retrain DNA Model</span>
        </button>
      </div>

      {/* Tabs */}
      <div className="flex space-x-1 bg-zinc-100 dark:bg-surface-900/50 p-1 rounded-xl border border-zinc-200 dark:border-surface-800/50 overflow-x-auto">
        {[
          { id: 'demographics', icon: Network, label: 'Global Taste Shifts' },
          { id: 'personalities', icon: Fingerprint, label: 'Personality Architect' },
          { id: 'recommendations', icon: TrendingUp, label: 'Recommendation Analytics' },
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

      <div className="bg-white dark:bg-surface-900 border border-zinc-200 dark:border-surface-800 rounded-xl overflow-hidden shadow-sm min-h-[500px]">
        {activeTab === 'demographics' && (
          <div className="p-6 md:p-8 space-y-6">
            <div className="grid grid-cols-1 md:grid-cols-3 gap-6">
              <div className="metric-card p-6">
                <div className="flex items-center gap-2 text-zinc-500 dark:text-zinc-400 text-xs font-semibold uppercase tracking-wider mb-2">
                  <TrendingUp size={16}/> Trending Genre
                </div>
                <div className="text-2xl md:text-3xl font-bold text-zinc-900 dark:text-white">Psychological Thriller</div>
                <div className="text-emerald-600 dark:text-emerald-400 text-xs mt-2 font-medium">+14% engagement this week</div>
              </div>
              <div className="metric-card p-6">
                <div className="flex items-center gap-2 text-zinc-500 dark:text-zinc-400 text-xs font-semibold uppercase tracking-wider mb-2">
                  <HeartPulse size={16}/> Binge Watch Rate
                </div>
                <div className="text-2xl md:text-3xl font-bold text-zinc-900 dark:text-white">4.2 Eps / Session</div>
                <div className="text-zinc-500 dark:text-zinc-400 text-xs mt-2 font-medium">-2% vs last month</div>
              </div>
              <div className="metric-card p-6">
                <div className="flex items-center gap-2 text-zinc-500 dark:text-zinc-400 text-xs font-semibold uppercase tracking-wider mb-2">
                  <Users size={16}/> Compatibility Matches
                </div>
                <div className="text-2xl md:text-3xl font-bold text-zinc-900 dark:text-white">142,509</div>
                <div className="text-emerald-600 dark:text-emerald-400 text-xs mt-2 font-medium">Generated watchlists</div>
              </div>
            </div>

            <div className="bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 p-6 rounded-xl">
              <h3 className="text-base font-bold text-zinc-900 dark:text-white mb-6">Macro Taste Distribution</h3>
              <div className="h-64 flex items-end gap-3">
                {[
                  { name: 'Action', height: 'h-[80%]' },
                  { name: 'Sci-Fi', height: 'h-[60%]' },
                  { name: 'Drama', height: 'h-[90%]' },
                  { name: 'Horror', height: 'h-[40%]' },
                  { name: 'Comedy', height: 'h-[75%]' },
                  { name: 'Docuseries', height: 'h-[30%]' },
                ].map(bar => (
                  <div key={bar.name} className="flex-1 flex flex-col items-center justify-end h-full">
                    <div className={`w-full rounded-t-sm ${bar.height} bg-zinc-800 dark:bg-zinc-200 hover:bg-zinc-950 dark:hover:bg-white transition-colors`}></div>
                    <span className="text-zinc-600 dark:text-zinc-400 text-xs mt-2 font-medium">{bar.name}</span>
                  </div>
                ))}
              </div>
            </div>
          </div>
        )}

        {activeTab === 'personalities' && (
          <div className="p-6 md:p-8">
            <h3 className="text-base font-bold text-zinc-900 dark:text-white mb-6">Archetype Configuration</h3>
            <div className="space-y-3">
              {[
                { name: 'The Explorer', desc: 'High variance in genres watched. Skips frequently.', pop: '34%' },
                { name: 'The Classicist', desc: '>60% watch time dedicated to pre-1990 films.', pop: '12%' },
                { name: 'The Blockbuster Fan', desc: 'Strong affinity for Action/Sci-Fi with >$100M budgets.', pop: '41%' },
                { name: 'The Critic', desc: 'Rates over 50% of watched content. Avoids mainstream.', pop: '13%' }
              ].map(arch => (
                <div key={arch.name} className="bg-zinc-50 dark:bg-zinc-950 border border-zinc-200 dark:border-zinc-800 p-4 rounded-xl flex justify-between items-center hover:bg-zinc-100 dark:hover:bg-zinc-900 transition-colors">
                  <div>
                    <h4 className="text-zinc-900 dark:text-white font-semibold text-sm">{arch.name}</h4>
                    <p className="text-zinc-500 dark:text-zinc-400 text-xs">{arch.desc}</p>
                  </div>
                  <div className="text-right">
                    <div className="text-zinc-900 dark:text-white font-bold text-lg">{arch.pop}</div>
                    <div className="text-zinc-500 text-xs">of Userbase</div>
                  </div>
                </div>
              ))}
            </div>
          </div>
        )}

        {activeTab === 'recommendations' && (
          <div className="p-12 flex flex-col items-center justify-center text-zinc-500 h-full">
             <Activity className="w-12 h-12 mb-3 text-zinc-300 dark:text-zinc-700 animate-pulse" />
             <h2 className="text-lg font-medium text-zinc-900 dark:text-white mb-1">Recommendation Engine Live</h2>
             <p className="text-sm text-zinc-500 dark:text-zinc-400">Collaborative filtering model synced to Neo4j graph cluster.</p>
          </div>
        )}
      </div>
    </div>
  )
}
