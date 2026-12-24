<script setup lang="ts">
import FiiStep from './FiiStep.vue'

export interface AgentLaneCard {
  num?: string
  title: string
  what: string
  how?: string
}

withDefaults(defineProps<{
  name: string
  tag?: string
  summary?: string
  owners?: string
  color?: 'blue' | 'teal' | 'purple' | 'navy'
  cards: AgentLaneCard[]
  step?: number | string
  anim?: 'fade' | 'fly-up' | 'wipe'
}>(), {
  color: 'blue',
  anim: 'fade',
})

function splitLines(s?: string) {
  return (s || '').split(/\\n|\n/).filter(Boolean)
}
</script>

<template>
  <FiiStep class="fii-agent-lane" :class="`c-${color}`" :step="step" :anim="anim">
    <div class="fii-lane-badge">
      <div class="fii-lane-top">
        <span v-if="tag" class="fii-lane-tag">{{ tag }}</span>
        <h3>
          <template v-for="(line, i) in splitLines(name)" :key="i">
            <br v-if="i > 0">{{ line }}
          </template>
        </h3>
        <p v-if="summary" class="fii-lane-sum">{{ summary }}</p>
      </div>
      <div v-if="owners" class="fii-lane-owners">{{ owners }}</div>
    </div>

    <div class="fii-lane-cards" :style="{ gridTemplateColumns: `repeat(${cards.length}, minmax(0, 1fr))` }">
      <div v-for="(card, idx) in cards" :key="idx" class="fii-lane-card">
        <div class="fii-lc-head">
          <em>{{ card.num || String(idx + 1).padStart(2, '0') }}</em>
          <b>{{ card.title }}</b>
        </div>
        <p class="fii-lc-what">{{ card.what }}</p>
        <p v-if="card.how" class="fii-lc-how">{{ card.how }}</p>
      </div>
    </div>
  </FiiStep>
</template>
