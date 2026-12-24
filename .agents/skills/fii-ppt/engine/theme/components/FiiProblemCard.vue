<script setup lang="ts">
import FiiStep from './FiiStep.vue'

withDefaults(defineProps<{
  title: string
  desc?: string
  solve?: string
  step?: number | string
  anim?: 'fade' | 'fly-up' | 'wipe'
  morph?: string
}>(), {
  anim: 'fade',
})
</script>

<template>
  <FiiStep class="fii-pcard" :step="step" :anim="anim" :morph="morph">
    <b>{{ title }}</b>
    <p v-if="desc">{{ desc }}</p>
    <em v-if="solve">{{ solve }}</em>
    <slot />
  </FiiStep>
</template>
