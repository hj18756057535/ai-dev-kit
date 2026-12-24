<script setup lang="ts">
import FiiStep from './FiiStep.vue'

withDefaults(defineProps<{
  headers: string[]
  rows: string[][]
  colWidths?: string[]
  compact?: boolean
  step?: number | string
  anim?: 'fade' | 'fly-up' | 'wipe'
}>(), {
  colWidths: () => [],
  compact: false,
  anim: 'fade',
})

function splitLines(s: string) {
  return (s || '').split(/\\n|\n/)
}
</script>

<template>
  <FiiStep :step="step" :anim="anim">
    <table class="fii-table" :class="{ compact }">
      <colgroup v-if="colWidths.length">
        <col v-for="(w, wi) in colWidths" :key="wi" :style="{ width: w }">
      </colgroup>
      <thead>
        <tr>
          <th v-for="(h, hi) in headers" :key="hi">{{ h }}</th>
        </tr>
      </thead>
      <tbody>
        <tr v-for="(row, ri) in rows" :key="ri">
          <td v-for="(cell, ci) in row" :key="ci">
            <template v-for="(line, li) in splitLines(cell)" :key="li">
              <br v-if="li > 0">{{ line }}
            </template>
          </td>
        </tr>
      </tbody>
    </table>
  </FiiStep>
</template>
