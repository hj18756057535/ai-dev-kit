<script setup lang="ts">
import FiiStep from './FiiStep.vue'

export interface KpiItem {
  value: string | number
  unit?: string
  label: string
  desc?: string
  color?: 'blue' | 'teal' | 'purple' | 'navy' | 'amber' | 'green' | 'red'
  step?: number | string
  anim?: 'fade' | 'fly-up' | 'wipe'
}

defineProps<{
  items: KpiItem[]
}>()
</script>

<template>
  <div class="fii-kpis" :style="{ '--kpi-cols': items.length }">
    <FiiStep
      v-for="(item, idx) in items"
      :key="idx"
      class="fii-kpi"
      :class="`c-${item.color || 'blue'}`"
      :step="item.step"
      :anim="item.anim || 'fly-up'"
    >
      <div class="kpi-val">
        {{ item.value }}<small v-if="item.unit">{{ item.unit }}</small>
      </div>
      <div class="kpi-label">{{ item.label }}</div>
      <div v-if="item.desc" class="kpi-desc">{{ item.desc }}</div>
    </FiiStep>
  </div>
</template>
