<script setup lang="ts">
import FiiStep from './FiiStep.vue'

export interface PillarBlock {
  label: string
  text: string
}

export interface PillarItem {
  num?: string
  title: string
  sub?: string
  color?: 'blue' | 'teal' | 'purple' | 'navy'
  blocks: PillarBlock[]
  outcome?: string
  step?: number | string
  anim?: 'fade' | 'fly-up' | 'wipe'
}

withDefaults(defineProps<{
  bannerTitle?: string
  bannerChips?: string[]
  items: PillarItem[]
  bannerStep?: number | string
}>(), {
  bannerChips: () => [],
})
</script>

<template>
  <div v-if="bannerTitle" class="fii-pillar-banner">
    <b>{{ bannerTitle }}</b>
    <div class="fii-pb-chips">
      <span v-for="(c, i) in bannerChips" :key="i">{{ c }}</span>
    </div>
  </div>
  <div class="fii-pillars" :style="{ gridTemplateColumns: `repeat(${items.length}, minmax(0, 1fr))` }">
    <FiiStep
      v-for="(item, idx) in items"
      :key="idx"
      class="fii-pillar"
      :class="`c-${item.color || 'blue'}`"
      :step="item.step"
      :anim="item.anim || 'fly-up'"
    >
      <div class="fii-pillar-head">
        <em>{{ item.num || String(idx + 1).padStart(2, '0') }}</em>
        <div>
          <h3>{{ item.title }}</h3>
          <span v-if="item.sub">{{ item.sub }}</span>
        </div>
      </div>
      <div class="fii-pillar-body">
        <div v-for="(blk, bi) in item.blocks" :key="bi" class="fii-pillar-blk">
          <b>{{ blk.label }}</b>
          <p>{{ blk.text }}</p>
        </div>
        <div v-if="item.outcome" class="fii-pillar-out">{{ item.outcome }}</div>
      </div>
    </FiiStep>
  </div>
</template>
