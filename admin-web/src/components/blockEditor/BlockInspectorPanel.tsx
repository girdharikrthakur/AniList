import React, { useId, useState } from 'react';
import {
  IconAlignCenter,
  IconAlignJustify,
  IconAlignLeft,
  IconAlignRight,
  IconColumns,
  IconCopy,
  IconLayers,
  IconSliders,
  IconTrash,
  IconUpload,
} from '../MinimalistIcons';
import { BlockDocument, BlockNode } from '../../types/blockEditor';
import { getBlockDefinition } from '../../lib/blockRegistry';
import {
  updateBlock,
  deleteBlock,
  duplicateBlock,
  moveBlockSibling,
  setColumnsCount,
} from '../../lib/blockOperations';

interface BlockInspectorPanelProps {
  document: BlockDocument;
  selectedBlockId: string | null;
  onSelectBlock: (id: string | null) => void;
  onChangeDocument: (newDoc: BlockDocument) => void;
  onOpenMediaLibrary: (onSelectUrl: (url: string) => void) => void;
  wordCount: number;
  readMinutes: number;
}

export const BlockInspectorPanel: React.FC<BlockInspectorPanelProps> = ({
  document: doc,
  selectedBlockId,
  onSelectBlock,
  onChangeDocument,
  onOpenMediaLibrary,
  wordCount,
  readMinutes,
}) => {
  const [activeTab, setActiveTab] = useState<'attributes' | 'responsive'>('attributes');
  const assetUrlId = useId();
  const altTextId = useId();
  const videoIdInputId = useId();
  const startSecondsId = useId();
  const spacerHeightId = useId();
  const mobileStackId = useId();
  const hideMobileId = useId();
  const hideDesktopId = useId();

  if (!selectedBlockId || !doc.blocks[selectedBlockId]) {
    // Document-level Summary View
    const totalBlocks = Object.keys(doc.blocks).length;
    return (
      <div
        tabIndex={0}
        role="region"
        aria-label="Document Inspector Panel"
        className="w-72 shrink-0 border-l border-slate-200/80 dark:border-white/10 bg-slate-50/50 dark:bg-slate-900/40 p-4 flex flex-col h-full min-h-0 overflow-y-auto"
      >
        <div className="flex items-center gap-2 pb-4 border-b border-slate-200 dark:border-white/10 mb-4">
          <IconSliders className="w-4 h-4 text-orange-500" />
          <h3 className="font-bold text-sm text-slate-900 dark:text-white">Document Inspector</h3>
        </div>

        <div className="space-y-4">
          <div className="p-4 rounded-xl bg-white dark:bg-slate-900 border border-slate-200 dark:border-white/10 space-y-3">
            <span className="text-[11px] font-semibold text-slate-400 uppercase tracking-wider">
              Document Metrics
            </span>
            <div className="grid grid-cols-2 gap-2 text-center">
              <div className="p-2 rounded-lg bg-slate-50 dark:bg-white/5">
                <div className="text-lg font-bold text-slate-900 dark:text-white">{wordCount}</div>
                <div className="text-[10px] text-slate-500">Words</div>
              </div>
              <div className="p-2 rounded-lg bg-slate-50 dark:bg-white/5">
                <div className="text-lg font-bold text-orange-500">{readMinutes} min</div>
                <div className="text-[10px] text-slate-500">Read Time</div>
              </div>
              <div className="p-2 rounded-lg bg-slate-50 dark:bg-white/5">
                <div className="text-lg font-bold text-slate-900 dark:text-white">{totalBlocks}</div>
                <div className="text-[10px] text-slate-500">Total Blocks</div>
              </div>
              <div className="p-2 rounded-lg bg-slate-50 dark:bg-white/5">
                <div className="text-lg font-bold text-slate-900 dark:text-white">
                  {doc.root_ids.length}
                </div>
                <div className="text-[10px] text-slate-500">Root Nodes</div>
              </div>
            </div>
          </div>

          <div className="p-4 rounded-xl border border-dashed border-slate-300 dark:border-white/10 text-center space-y-2">
            <IconLayers className="w-8 h-8 text-slate-400 mx-auto" />
            <p className="text-xs font-semibold text-slate-700 dark:text-slate-300">
              No Block Selected
            </p>
            <p className="text-[11px] text-slate-500 leading-relaxed">
              Click any block in the canvas to inspect and configure typography, aspect ratios,
              layout ratios, responsive rules, and custom styling.
            </p>
          </div>
        </div>
      </div>
    );
  }

  const node: BlockNode = doc.blocks[selectedBlockId];
  const def = getBlockDefinition(node.type);

  const handleUpdateAttr = (key: string, val: any) => {
    onChangeDocument(
      updateBlock(doc, node.id, {
        attributes: { [key]: val },
      })
    );
  };

  const handleUpdateResponsive = (key: string, val: any) => {
    onChangeDocument(
      updateBlock(doc, node.id, {
        responsive: { [key]: val },
      })
    );
  };

  return (
    <div className="w-72 shrink-0 border-l border-slate-200/80 dark:border-white/10 bg-slate-50/50 dark:bg-slate-900/40 p-4 flex flex-col h-full min-h-0 overflow-y-auto">
      {/* Header with Block Info & Actions */}
      <div className="pb-3 border-b border-slate-200 dark:border-white/10 mb-4">
        <div className="flex items-center justify-between">
          <div className="flex items-center gap-2">
            <span className="text-[10px] font-mono px-2 py-0.5 rounded-full bg-orange-500/10 text-orange-600 dark:text-orange-400 font-bold uppercase">
              {node.type}
            </span>
            <span className="font-bold text-sm text-slate-900 dark:text-white truncate">
              {def.label}
            </span>
          </div>

          <div className="flex items-center gap-1">
            <button
              type="button"
              title="Duplicate"
              aria-label={`Duplicate ${def.label} block`}
              onClick={() => {
                const { newDoc, newBlockId } = duplicateBlock(doc, node.id);
                onChangeDocument(newDoc);
                onSelectBlock(newBlockId);
              }}
              className="p-1 hover:bg-slate-200 dark:hover:bg-white/10 rounded transition text-slate-500"
            >
              <IconCopy className="w-3.5 h-3.5" />
            </button>
            <button
              type="button"
              title="Delete"
              aria-label={`Delete ${def.label} block`}
              onClick={() => {
                const updated = deleteBlock(doc, node.id);
                onChangeDocument(updated);
                onSelectBlock(null);
              }}
              className="p-1 hover:bg-red-500/10 text-red-500 rounded transition"
            >
              <IconTrash className="w-3.5 h-3.5" />
            </button>
          </div>
        </div>
        <p className="text-[11px] text-slate-500 mt-1">{def.description}</p>
      </div>

      {/* Tabs */}
      <div className="flex items-center gap-1 p-1 bg-slate-200/60 dark:bg-white/5 rounded-xl mb-4 text-xs font-semibold">
        <button
          type="button"
          onClick={() => setActiveTab('attributes')}
          className={`flex-1 py-1 rounded-lg transition ${
            activeTab === 'attributes'
              ? 'bg-white dark:bg-slate-900 text-slate-900 dark:text-white shadow-sm'
              : 'text-slate-500 hover:text-slate-900 dark:hover:text-white'
          }`}
        >
          Attributes
        </button>
        <button
          type="button"
          onClick={() => setActiveTab('responsive')}
          className={`flex-1 py-1 rounded-lg transition ${
            activeTab === 'responsive'
              ? 'bg-white dark:bg-slate-900 text-slate-900 dark:text-white shadow-sm'
              : 'text-slate-500 hover:text-slate-900 dark:hover:text-white'
          }`}
        >
          Responsive
        </button>
      </div>

      {/* Tab 1: Attributes */}
      {activeTab === 'attributes' && (
        <div className="space-y-4 text-xs">
          {/* Paragraph / Rich Text Settings */}
          {(node.type === 'paragraph' || node.type === 'rich_text') && (
            <>
              <div>
                <label className="font-semibold text-slate-600 dark:text-slate-300 mb-1.5 block">
                  Text Alignment
                </label>
                <div className="flex items-center gap-1 bg-white dark:bg-slate-900 p-1 rounded-lg border border-slate-200 dark:border-white/10">
                  {(['left', 'center', 'right', 'justify'] as const).map((align) => (
                    <button
                      key={align}
                      type="button"
                      aria-label={`Align text ${align}`}
                      onClick={() => handleUpdateAttr('align', align)}
                      className={`flex-1 p-1.5 rounded flex items-center justify-center transition ${
                        (node.attributes.align || 'left') === align
                          ? 'bg-orange-500 text-white'
                          : 'text-slate-500 hover:text-slate-900 dark:hover:text-white'
                      }`}
                    >
                      {align === 'left' && <IconAlignLeft className="w-3.5 h-3.5" />}
                      {align === 'center' && <IconAlignCenter className="w-3.5 h-3.5" />}
                      {align === 'right' && <IconAlignRight className="w-3.5 h-3.5" />}
                      {align === 'justify' && <IconAlignJustify className="w-3.5 h-3.5" />}
                    </button>
                  ))}
                </div>
              </div>

              <div>
                <label className="font-semibold text-slate-600 dark:text-slate-300 mb-1.5 block">
                  Font Scale
                </label>
                <div className="grid grid-cols-4 gap-1">
                  {(['sm', 'base', 'lg', 'xl'] as const).map((size) => (
                    <button
                      key={size}
                      type="button"
                      onClick={() => handleUpdateAttr('fontSize', size)}
                      className={`py-1 rounded font-semibold text-xs transition border ${
                        (node.attributes.fontSize || 'base') === size
                          ? 'bg-orange-500 text-white border-orange-500'
                          : 'bg-white dark:bg-slate-900 text-slate-600 dark:text-slate-300 border-slate-200 dark:border-white/10'
                      }`}
                    >
                      {size}
                    </button>
                  ))}
                </div>
              </div>
            </>
          )}

          {/* Heading Settings */}
          {node.type === 'heading' && (
            <>
              <div>
                <label className="font-semibold text-slate-600 dark:text-slate-300 mb-1.5 block">
                  Heading Level
                </label>
                <div className="grid grid-cols-6 gap-1">
                  {[1, 2, 3, 4, 5, 6].map((lvl) => (
                    <button
                      key={lvl}
                      type="button"
                      onClick={() => handleUpdateAttr('level', lvl)}
                      className={`py-1.5 rounded font-bold text-xs transition border ${
                        (node.attributes.level || 2) === lvl
                          ? 'bg-orange-500 text-white border-orange-500'
                          : 'bg-white dark:bg-slate-900 text-slate-600 dark:text-slate-300 border-slate-200 dark:border-white/10'
                      }`}
                    >
                      H{lvl}
                    </button>
                  ))}
                </div>
              </div>

              <div>
                <label className="font-semibold text-slate-600 dark:text-slate-300 mb-1.5 block">
                  Heading Alignment
                </label>
                <div className="flex items-center gap-1 bg-white dark:bg-slate-900 p-1 rounded-lg border border-slate-200 dark:border-white/10">
                  {(['left', 'center', 'right'] as const).map((align) => (
                    <button
                      key={align}
                      type="button"
                      aria-label={`Align heading ${align}`}
                      onClick={() => handleUpdateAttr('align', align)}
                      className={`flex-1 p-1.5 rounded flex items-center justify-center transition ${
                        (node.attributes.align || 'left') === align
                          ? 'bg-orange-500 text-white'
                          : 'text-slate-500 hover:text-slate-900 dark:hover:text-white'
                      }`}
                    >
                      {align === 'left' && <IconAlignLeft className="w-3.5 h-3.5" />}
                      {align === 'center' && <IconAlignCenter className="w-3.5 h-3.5" />}
                      {align === 'right' && <IconAlignRight className="w-3.5 h-3.5" />}
                    </button>
                  ))}
                </div>
              </div>
            </>
          )}

          {/* Image Settings */}
          {node.type === 'image' && (
            <>
              <div>
                <label htmlFor={assetUrlId} className="font-semibold text-slate-600 dark:text-slate-300 mb-1.5 block">
                  Asset URL
                </label>
                <div className="space-y-2">
                  <input
                    id={assetUrlId}
                    type="text"
                    value={node.attributes.url || ''}
                    onChange={(e) => handleUpdateAttr('url', e.target.value)}
                    placeholder="https://..."
                    className="w-full bg-white dark:bg-slate-900 border border-slate-200 dark:border-white/10 rounded-lg p-2 text-xs text-slate-800 dark:text-slate-200 focus:outline-none focus:ring-1 focus:ring-orange-500"
                  />
                  <button
                    type="button"
                    onClick={() => {
                      onOpenMediaLibrary((url) => handleUpdateAttr('url', url));
                    }}
                    className="w-full py-1.5 rounded-lg bg-orange-500/10 text-orange-600 dark:text-orange-400 font-semibold hover:bg-orange-500/20 transition flex items-center justify-center gap-1.5"
                  >
                    <IconUpload className="w-3.5 h-3.5" />
                    Browse Media Library
                  </button>
                </div>
              </div>

              <div>
                <label className="font-semibold text-slate-600 dark:text-slate-300 mb-1.5 block">
                  Aspect Ratio
                </label>
                <div className="grid grid-cols-4 gap-1">
                  {(['16:9', '4:3', '1:1', '21:9'] as const).map((ratio) => (
                    <button
                      key={ratio}
                      type="button"
                      onClick={() => handleUpdateAttr('aspect_ratio', ratio)}
                      className={`py-1 rounded font-semibold text-[11px] transition border ${
                        (node.attributes.aspect_ratio || '16:9') === ratio
                          ? 'bg-orange-500 text-white border-orange-500'
                          : 'bg-white dark:bg-slate-900 text-slate-600 dark:text-slate-300 border-slate-200 dark:border-white/10'
                      }`}
                    >
                      {ratio}
                    </button>
                  ))}
                </div>
              </div>

              <div>
                <label htmlFor={altTextId} className="font-semibold text-slate-600 dark:text-slate-300 mb-1.5 block">
                  Alt Text (Accessibility)
                </label>
                <input
                  id={altTextId}
                  type="text"
                  value={node.attributes.alt || ''}
                  onChange={(e) => handleUpdateAttr('alt', e.target.value)}
                  placeholder="Describe image for screen readers..."
                  className="w-full bg-white dark:bg-slate-900 border border-slate-200 dark:border-white/10 rounded-lg p-2 text-xs text-slate-800 dark:text-slate-200 focus:outline-none focus:ring-1 focus:ring-orange-500"
                />
              </div>
            </>
          )}

          {/* YouTube Settings */}
          {node.type === 'youtube' && (
            <>
              <div>
                <label htmlFor={videoIdInputId} className="font-semibold text-slate-600 dark:text-slate-300 mb-1.5 block">
                  Video ID
                </label>
                <input
                  id={videoIdInputId}
                  type="text"
                  value={node.attributes.video_id || ''}
                  onChange={(e) => handleUpdateAttr('video_id', e.target.value)}
                  placeholder="e.g. dQw4w9WgXcQ"
                  className="w-full bg-white dark:bg-slate-900 border border-slate-200 dark:border-white/10 rounded-lg p-2 text-xs font-mono text-slate-800 dark:text-slate-200 focus:outline-none focus:ring-1 focus:ring-orange-500"
                />
              </div>

              <div>
                <label htmlFor={startSecondsId} className="font-semibold text-slate-600 dark:text-slate-300 mb-1.5 block">
                  Start Seconds (Offset)
                </label>
                <input
                  id={startSecondsId}
                  type="number"
                  min="0"
                  value={node.attributes.start_seconds || 0}
                  onChange={(e) => handleUpdateAttr('start_seconds', parseInt(e.target.value) || 0)}
                  className="w-full bg-white dark:bg-slate-900 border border-slate-200 dark:border-white/10 rounded-lg p-2 text-xs font-mono text-slate-800 dark:text-slate-200 focus:outline-none focus:ring-1 focus:ring-orange-500"
                />
              </div>
            </>
          )}

          {/* Columns Settings */}
          {node.type === 'columns' && (
            <>
              <div>
                <label className="font-semibold text-slate-600 dark:text-slate-300 mb-1.5 block">
                  Column Count (Side-by-Side)
                </label>
                <div className="grid grid-cols-5 gap-1">
                  {[2, 3, 4, 5, 6].map((count) => {
                    const currentCount = node.attributes.columns_count || (node.children || []).length || 2;
                    return (
                      <button
                        key={count}
                        type="button"
                        onClick={() => onChangeDocument(setColumnsCount(doc, node.id, count))}
                        className={`py-1.5 rounded font-bold text-xs transition border ${
                          currentCount === count
                            ? 'bg-orange-500 text-white border-orange-500'
                            : 'bg-white dark:bg-slate-900 text-slate-600 dark:text-slate-300 border-slate-200 dark:border-white/10'
                        }`}
                      >
                        {count}
                      </button>
                    );
                  })}
                </div>
              </div>

              <div>
                <label className="font-semibold text-slate-600 dark:text-slate-300 mb-1.5 block">
                  Column Proportions
                </label>
                <div className="grid grid-cols-2 gap-1.5">
                  {(['50-50', '60-40', '70-30', '30-70', '33-33-33', '25-50-25', '25-25-25-25'] as const).map((r) => (
                    <button
                      key={r}
                      type="button"
                      onClick={() => handleUpdateAttr('ratio', r)}
                      className={`p-1.5 rounded font-mono text-xs transition border ${
                        (node.attributes.ratio || '50-50') === r
                          ? 'bg-orange-500 text-white border-orange-500'
                          : 'bg-white dark:bg-slate-900 text-slate-600 dark:text-slate-300 border-slate-200 dark:border-white/10'
                      }`}
                    >
                      {r}
                    </button>
                  ))}
                </div>
              </div>

              <div>
                <label className="font-semibold text-slate-600 dark:text-slate-300 mb-1.5 block">
                  Column Gap
                </label>
                <div className="grid grid-cols-4 gap-1">
                  {[
                    { id: 'gap-2', label: '8px' },
                    { id: 'gap-4', label: '16px' },
                    { id: 'gap-6', label: '24px' },
                    { id: 'gap-8', label: '32px' },
                  ].map((g) => (
                    <button
                      key={g.id}
                      type="button"
                      onClick={() => handleUpdateAttr('gap', g.id)}
                      className={`py-1 rounded font-semibold text-xs transition border ${
                        (node.attributes.gap || 'gap-4') === g.id
                          ? 'bg-orange-500 text-white border-orange-500'
                          : 'bg-white dark:bg-slate-900 text-slate-600 dark:text-slate-300 border-slate-200 dark:border-white/10'
                      }`}
                    >
                      {g.label}
                    </button>
                  ))}
                </div>
              </div>
            </>
          )}

          {/* Single Column Slot Settings */}
          {node.type === 'column' && (
            <div className="p-3 rounded-xl bg-orange-500/[0.04] border border-orange-500/20 space-y-2">
              <span className="font-bold text-xs text-orange-600 dark:text-orange-400 block">
                Column Slot Container
              </span>
              <p className="text-[11px] text-slate-500 leading-relaxed">
                This column sits horizontally beside other columns. You can add or drag paragraphs,
                images, headings, and videos inside this specific slot.
              </p>
              {node.parent_id && (
                <button
                  type="button"
                  onClick={() => onSelectBlock(node.parent_id)}
                  className="w-full py-1.5 rounded-lg bg-orange-500/10 text-orange-600 dark:text-orange-400 text-xs font-semibold hover:bg-orange-500/20 transition flex items-center justify-center gap-1.5"
                >
                  <IconColumns className="w-3.5 h-3.5" />
                  Select Parent Columns Container
                </button>
              )}
            </div>
          )}

          {/* Callout Settings */}
          {node.type === 'callout' && (
            <div>
              <label className="font-semibold text-slate-600 dark:text-slate-300 mb-1.5 block">
                Callout Tone
              </label>
              <div className="grid grid-cols-2 gap-1.5">
                {(['info', 'warning', 'success', 'alert'] as const).map((tone) => (
                  <button
                    key={tone}
                    type="button"
                    onClick={() => handleUpdateAttr('tone', tone)}
                    className={`py-1.5 rounded capitalize font-medium text-xs transition border ${
                      (node.attributes.tone || 'info') === tone
                        ? 'bg-orange-500 text-white border-orange-500'
                        : 'bg-white dark:bg-slate-900 text-slate-600 dark:text-slate-300 border-slate-200 dark:border-white/10'
                    }`}
                  >
                    {tone}
                  </button>
                ))}
              </div>
            </div>
          )}

          {/* Spacer Settings */}
          {node.type === 'spacer' && (
            <div>
              <div className="flex items-center justify-between font-semibold text-slate-600 dark:text-slate-300 mb-1.5">
                <label htmlFor={spacerHeightId}>Height</label>
                <span className="font-mono text-orange-500">{node.attributes.heightPx || 32}px</span>
              </div>
              <input
                id={spacerHeightId}
                type="range"
                min="8"
                max="128"
                step="8"
                value={node.attributes.heightPx || 32}
                onChange={(e) => handleUpdateAttr('heightPx', parseInt(e.target.value) || 32)}
                className="w-full accent-orange-500 cursor-pointer"
              />
            </div>
          )}

          {/* Rating Card Settings */}
          {node.type === 'rating_card' && (
            <div>
              <label className="font-semibold text-slate-600 dark:text-slate-300 mb-1.5 block">
                Score Metrics
              </label>
              <div className="space-y-2">
                {Object.entries(node.attributes.scores || {}).map(([key, val]) => (
                  <div key={key} className="flex items-center justify-between gap-2">
                    <span className="text-slate-700 dark:text-slate-300 font-medium truncate">
                      {key}
                    </span>
                    <input
                      type="number"
                      step="0.1"
                      min="0"
                      max="10"
                      aria-label={`${key} score`}
                      value={val as number}
                      onChange={(e) => {
                        const num = parseFloat(e.target.value) || 0;
                        handleUpdateAttr('scores', {
                          ...(node.attributes.scores || {}),
                          [key]: num,
                        });
                      }}
                      className="w-16 bg-white dark:bg-slate-900 border border-slate-200 dark:border-white/10 rounded px-1.5 py-0.5 text-right font-mono font-bold text-orange-500"
                    />
                  </div>
                ))}
              </div>
            </div>
          )}
        </div>
      )}

      {/* Tab 2: Responsive Settings */}
      {activeTab === 'responsive' && (
        <div className="space-y-4 text-xs">
          <div className="p-3 rounded-xl bg-white dark:bg-slate-900 border border-slate-200 dark:border-white/10 space-y-3">
            <div className="flex items-center justify-between">
              <div>
                <label htmlFor={mobileStackId} className="font-semibold text-slate-800 dark:text-slate-200 block">
                  Stack on Mobile
                </label>
                <span className="text-[10px] text-slate-500">
                  Switch horizontal columns into a vertical column on mobile screens
                </span>
              </div>
              <input
                id={mobileStackId}
                type="checkbox"
                checked={node.responsive?.mobileStack ?? true}
                onChange={(e) => handleUpdateResponsive('mobileStack', e.target.checked)}
                className="accent-orange-500 rounded cursor-pointer w-4 h-4"
              />
            </div>

            <div className="border-t border-slate-100 dark:border-white/5 pt-2 flex items-center justify-between">
              <div>
                <label htmlFor={hideMobileId} className="font-semibold text-slate-800 dark:text-slate-200 block">
                  Hide on Mobile
                </label>
                <span className="text-[10px] text-slate-500">
                  Omit this block on viewports smaller than 640px
                </span>
              </div>
              <input
                id={hideMobileId}
                type="checkbox"
                checked={node.responsive?.hideOnMobile ?? false}
                onChange={(e) => handleUpdateResponsive('hideOnMobile', e.target.checked)}
                className="accent-orange-500 rounded cursor-pointer w-4 h-4"
              />
            </div>

            <div className="border-t border-slate-100 dark:border-white/5 pt-2 flex items-center justify-between">
              <div>
                <label htmlFor={hideDesktopId} className="font-semibold text-slate-800 dark:text-slate-200 block">
                  Hide on Desktop
                </label>
                <span className="text-[10px] text-slate-500">
                  Show exclusively on mobile viewports
                </span>
              </div>
              <input
                id={hideDesktopId}
                type="checkbox"
                checked={node.responsive?.hideOnDesktop ?? false}
                onChange={(e) => handleUpdateResponsive('hideOnDesktop', e.target.checked)}
                className="accent-orange-500 rounded cursor-pointer w-4 h-4"
              />
            </div>
          </div>
        </div>
      )}
    </div>
  );
};
