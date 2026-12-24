<script setup lang="ts">
import FiiStep from './FiiStep.vue'

withDefaults(defineProps<{
  src: string
  alt?: string
  caption?: string
  step?: number | string
  anim?: 'fade' | 'fly-up' | 'wipe'
  morph?: string
}>(), {
  alt: '',
  anim: 'fade',
})
</script>

<template>
  <FiiStep tag="figure" class="fii-figure" :step="step" :anim="anim" :morph="morph">
    <img :src="src" :alt="alt" />
    <figcaption v-if="caption">{{ caption }}</figcaption>
  </FiiStep>
</template>
