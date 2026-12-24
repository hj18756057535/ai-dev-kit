<script setup lang="ts">
import FiiStep from './FiiStep.vue'

withDefaults(defineProps<{
  title: string
  what: string
  how?: string
  step?: number | string
  anim?: 'fade' | 'fly-up' | 'wipe'
  morph?: string
}>(), {
  anim: 'fade',
})

function splitLines(s: string) {
  return (s || '').split(/\\n|\n/)
}
</script>

<template>
  <FiiStep class="fii-cap-row" :step="step" :anim="anim" :morph="morph">
    <h3>
      <template v-for="(line, i) in splitLines(title)" :key="i">
        <br v-if="i > 0">{{ line }}
      </template>
    </h3>
    <p>{{ what }}</p>
    <p v-if="how" class="how">{{ how }}</p>
  </FiiStep>
</template>
