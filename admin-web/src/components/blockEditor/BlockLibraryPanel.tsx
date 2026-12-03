import React, { useState, useMemo } from 'react';
import {
  Type,
  Heading,
  Quote,
  AlertCircle,
  Code,
  List,
  EyeOff,
  Table,
  Minus,
  Image as ImageIcon,
  LayoutGrid,
  Youtube,
  Video,
  Music,
  Box,
  Columns,
  MoveVertical,
  BarChart2,
  ChevronDown,
  GitCommit,
  MousePointer,
  Search,
  Plus,
} from 'lucide-react';
import { BLOCK_DEFINITIONS } from '../../lib/blockRegistry';
import { BlockCategory, BlockType } from '../../types/blockEditor';

interface BlockLibraryPanelProps {
  onInsertBlock: (type: BlockType) => void;
  onInsertColumns?: (count: number, ratio?: string) => void;
}

const CATEGORY_TABS: { id: BlockCategory | 'all'; label: string }[] = [
  { id: 'all', label: 'All' },
  { id: 'layout', label: 'Layout & Cols' },
  { id: 'text', label: 'Text' },
  { id: 'media', label: 'Media' },
  { id: 'advanced', label: 'Advanced' },
];

export const BlockLibraryPanel: React.FC<BlockLibraryPanelProps> = ({
  onInsertBlock,
  onInsertColumns,
}) => {
  const [activeCategory, setActiveCategory] = useState<BlockCategory | 'all'>('all');
  const [search, setSearch] = useState('');

  const filteredBlocks = useMemo(() => {
    return BLOCK_DEFINITIONS.filter((b) => {
      if (activeCategory !== 'all' && b.category !== activeCategory) return false;
      if (search.trim()) {
        const q = search.toLowerCase();
        return b.label.toLowerCase().includes(q) || b.description.toLowerCase().includes(q);
      }
      return true;
    });
  }, [activeCategory, search]);

  const renderIcon = (iconName: string) => {
    const props = { className: 'h-4 w-4 shrink-0 text-orange-500' };
    switch (iconName) {
      case 'Type':
        return <Type {...props} />;
      case 'Heading':
        return <Heading {...props} />;
      case 'Quote':
        return <Quote {...props} />;
      case 'AlertCircle':
        return <AlertCircle {...props} />;
      case 'Code':
        return <Code {...props} />;
      case 'List':
        return <List {...props} />;
      case 'EyeOff':
        return <EyeOff {...props} />;
      case 'Table':
        return <Table {...props} />;
      case 'Minus':
        return <Minus {...props} />;
      case 'Image':
        return <ImageIcon {...props} />;
      case 'LayoutGrid':
        return <LayoutGrid {...props} />;
      case 'Youtube':
        return <Youtube {...props} />;
      case 'Video':
        return <Video {...props} />;
      case 'Music':
        return <Music {...props} />;
      case 'Box':
        return <Box {...props} />;
      case 'Columns':
        return <Columns {...props} />;
      case 'MoveVertical':
        return <MoveVertical {...props} />;
      case 'BarChart2':
        return <BarChart2 {...props} />;
      case 'ChevronDown':
        return <ChevronDown {...props} />;
      case 'GitCommit':
        return <GitCommit {...props} />;
      case 'MousePointer':
        return <MousePointer {...props} />;
      default:
        return <Type {...props} />;
    }
  };

  return (
    <div className="flex flex-col h-full space-y-3 text-xs min-h-0">
      {/* Search Input */}
      <div className="relative shrink-0">
        <Search className="absolute left-2.5 top-1/2 -translate-y-1/2 h-3.5 w-3.5 text-slate-400" />
        <input
          type="text"
          value={search}
          onChange={(e) => setSearch(e.target.value)}
          placeholder="Search block types..."
          className="w-full pl-8 pr-3 py-1.5 rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-white/5 text-xs outline-none focus:border-orange-500"
        />
      </div>

      {/* Category Pills */}
      <div className="flex flex-wrap gap-1 border-b border-slate-200/70 dark:border-white/5 pb-2 shrink-0">
        {CATEGORY_TABS.map((tab) => (
          <button
            key={tab.id}
            onClick={() => setActiveCategory(tab.id)}
            className={`px-2 py-1 rounded-md text-[11px] font-medium transition ${
              activeCategory === tab.id
                ? 'bg-orange-600 text-white font-bold shadow-xs'
                : 'text-slate-500 hover:text-slate-900 dark:hover:text-slate-200 hover:bg-slate-100 dark:hover:bg-white/5'
            }`}
          >
            {tab.label}
          </button>
        ))}
      </div>

      {/* Block List */}
      <div className="flex-1 min-h-0 overflow-y-auto space-y-1.5 pr-1">
        {(activeCategory === 'all' || activeCategory === 'layout') && !search && (
          <div className="p-2.5 rounded-xl bg-orange-500/[0.04] border border-orange-500/20 space-y-2 mb-2">
            <span className="font-bold text-[11px] text-orange-600 dark:text-orange-400 block uppercase tracking-wider">
              Horizontal Column Presets
            </span>
            <div className="grid grid-cols-2 gap-1.5">
              <button
                type="button"
                onClick={() =>
                  onInsertColumns ? onInsertColumns(2, '50-50') : onInsertBlock('columns')
                }
                className="p-2 rounded-lg bg-white dark:bg-slate-900 border border-slate-200 dark:border-white/10 hover:border-orange-500 text-left transition"
              >
                <div className="font-bold text-xs text-slate-800 dark:text-slate-100 flex items-center gap-1">
                  <Columns className="w-3.5 h-3.5 text-orange-500" />
                  <span>2 Columns</span>
                </div>
                <div className="text-[10px] text-slate-400 mt-0.5">50% / 50% split</div>
              </button>

              <button
                type="button"
                onClick={() =>
                  onInsertColumns ? onInsertColumns(3, '33-33-33') : onInsertBlock('columns')
                }
                className="p-2 rounded-lg bg-white dark:bg-slate-900 border border-slate-200 dark:border-white/10 hover:border-orange-500 text-left transition"
              >
                <div className="font-bold text-xs text-slate-800 dark:text-slate-100 flex items-center gap-1">
                  <Columns className="w-3.5 h-3.5 text-orange-500" />
                  <span>3 Columns</span>
                </div>
                <div className="text-[10px] text-slate-400 mt-0.5">33% trio</div>
              </button>

              <button
                type="button"
                onClick={() =>
                  onInsertColumns ? onInsertColumns(4, '25-25-25-25') : onInsertBlock('columns')
                }
                className="p-2 rounded-lg bg-white dark:bg-slate-900 border border-slate-200 dark:border-white/10 hover:border-orange-500 text-left transition"
              >
                <div className="font-bold text-xs text-slate-800 dark:text-slate-100 flex items-center gap-1">
                  <Columns className="w-3.5 h-3.5 text-orange-500" />
                  <span>4 Columns</span>
                </div>
                <div className="text-[10px] text-slate-400 mt-0.5">25% quad</div>
              </button>

              <button
                type="button"
                onClick={() =>
                  onInsertColumns ? onInsertColumns(2, '60-40') : onInsertBlock('columns')
                }
                className="p-2 rounded-lg bg-white dark:bg-slate-900 border border-slate-200 dark:border-white/10 hover:border-orange-500 text-left transition"
              >
                <div className="font-bold text-xs text-slate-800 dark:text-slate-100 flex items-center gap-1">
                  <Columns className="w-3.5 h-3.5 text-orange-500" />
                  <span>60 / 40 Split</span>
                </div>
                <div className="text-[10px] text-slate-400 mt-0.5">Text & Media</div>
              </button>
            </div>
          </div>
        )}

        {filteredBlocks.map((def) => (
          <div
            key={def.type}
            draggable
            onDragStart={(e) => {
              e.dataTransfer.setData('application/json', JSON.stringify({ action: 'insert_block', type: def.type }));
            }}
            onClick={() => onInsertBlock(def.type)}
            className="group flex items-start gap-2.5 p-2 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] hover:border-orange-500/60 hover:bg-orange-500/[0.02] cursor-pointer transition select-none shadow-xs"
          >
            <div className="mt-0.5 p-1.5 rounded-lg bg-orange-500/10 dark:bg-orange-500/15 group-hover:scale-105 transition">
              {renderIcon(def.iconName)}
            </div>
            <div className="flex-1 min-w-0">
              <div className="flex items-center justify-between">
                <span className="font-semibold text-slate-800 dark:text-slate-100 truncate">
                  {def.label}
                </span>
                <span className="text-[10px] text-slate-400 opacity-0 group-hover:opacity-100 transition flex items-center gap-0.5">
                  <Plus className="h-3 w-3" /> Add
                </span>
              </div>
              <p className="text-[10px] text-slate-400 line-clamp-1 mt-0.5">
                {def.description}
              </p>
            </div>
          </div>
        ))}
      </div>
    </div>
  );
};
