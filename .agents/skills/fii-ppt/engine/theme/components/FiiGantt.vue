<script setup lang="ts">
import FiiStep from './FiiStep.vue'

export interface GanttBar {
  start: number // 1-based column index
  end: number   // 1-based inclusive end column index
  label: string
  tone?: 'b1' | 'b2' | 'b3' | 'b4' | 'key' | 'soft' | 'new'
}

export interface GanttRow {
  label: string
  bars: GanttBar[]
  step?: number | string
  anim?: 'fade' | 'fly-up' | 'wipe'
}

export interface GanttMilestone {
  col: number // 1-based column index
  label: string
}

withDefaults(defineProps<{
  columns: string[]
  rows: GanttRow[]
  compact?: boolean
  dense?: boolean
  milestoneLabel?: string
  milestones?: GanttMilestone[]
  milestoneStep?: number | string
  milestoneAnim?: 'fade' | 'fly-up' | 'wipe'
}>(), {
  compact: false,
  dense: false,
  milestoneLabel: '关键里程碑',
  milestones: () => [],
  milestoneAnim: 'fade',
})

function splitLines(s: string) {
  return (s || '').split(/\\n|\n/).filter(Boolean)
}
</script>

<template>
  <div class="fii-gantt" :class="{ compact, dense }" :style="{ '--gantt-cols': columns.length }">
    <div class="fii-g-row fii-g-head">
      <span class="fii-g-label"></span>
      <span v-for="(col, ci) in columns" :key="ci">{{ col }}</span>
    </div>

    <FiiStep
      v-for="(row, ri) in rows"
      :key="ri"
      class="fii-g-row"
      :step="row.step"
      :anim="row.anim || 'wipe'"
    >
      <span class="fii-g-label">
        <template v-for="(line, li) in splitLines(row.label)" :key="li">
          <br v-if="li > 0">{{ line }}
        </template>
      </span>
      <span
        v-for="(bar, bi) in row.bars"
        :key="bi"
        class="fii-g-bar"
        :class="bar.tone || 'b1'"
        :style="{ gridColumn: `${bar.start + 1} / ${bar.end + 2}` }"
      >
        <template v-for="(line, li) in splitLines(bar.label)" :key="li">
          <br v-if="li > 0">{{ line }}
        </template>
      </span>
    </FiiStep>

    <FiiStep
      v-if="milestones.length"
      class="fii-g-row fii-g-ms"
      :step="milestoneStep"
      :anim="milestoneAnim"
    >
      <span class="fii-g-label">{{ milestoneLabel }}</span>
      <span
        v-for="(m, mi) in milestones"
        :key="mi"
        class="fii-ms"
        :style="{ gridColumn: `${m.col + 1} / ${m.col + 2}` }"
      >
        <i>◆</i>
        <template v-for="(line, li) in splitLines(m.label)" :key="li">
          <br v-if="li > 0">{{ line }}
        </template>
      </span>
    </FiiStep>
  </div>
</template>
