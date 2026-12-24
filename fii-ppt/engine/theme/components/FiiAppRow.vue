<script setup lang="ts">
import FiiStep from './FiiStep.vue'

withDefaults(defineProps<{
  title: string
  desc?: string
  techs: string[]
  color?: 'blue' | 'teal' | 'purple' | 'navy' | 'amber' | 'green'
  step?: number | string
  anim?: 'fade' | 'fly-up' | 'wipe'
  morph?: string
}>(), {
  color: 'blue',
  anim: 'fade',
})
</script>

<template>
  <FiiStep class="fii-app-row" :step="step" :anim="anim" :morph="morph">
    <div class="fii-app-box" :class="`c-${color}`">
      <h3>{{ title }}</h3>
      <p v-if="desc">{{ desc }}</p>
    </div>
    <div class="fii-tech-box">
      <span v-for="(t, i) in techs" :key="i">{{ t }}</span>
    </div>
  </FiiStep>
</template>
