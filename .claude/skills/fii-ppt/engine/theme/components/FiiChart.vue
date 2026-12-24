<script setup lang="ts">
const props = withDefaults(defineProps<{
  labels: string[]
  values: number[]
  series: string
  source: string
  height?: number
  color?: string
}>(), { height: 440, color: '#2a5bd3' })
</script>

<template>
  <div class="fii-chart" :data-fii-chart="JSON.stringify(props)" :style="{ height: height + 'px' }">
    <div v-for="(value, i) in values" :key="i">
      <strong>{{ value }}</strong>
      <div :style="{backgroundColor: color, height: (value / Math.max(1, ...values)) * 73 + '%'}" />
      <span>{{ labels[i] }}</span>
    </div>
  </div>
</template>

<style scoped>
.fii-chart { display: flex; color: #1d2c5e; font-size: 26px; }
.fii-chart > div { flex: 1; display: flex; flex-direction: column; align-items: center; justify-content: end; gap: 8px; }
.fii-chart > div > div { width: 58%; }
</style>
