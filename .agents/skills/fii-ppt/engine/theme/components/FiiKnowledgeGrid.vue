<script setup lang="ts">
import FiiStep from './FiiStep.vue'

export interface KnowledgeRepo {
  title: string
  content: string
  target: string
}

export interface KnowledgeGraphItem {
  title: string
  chain: string
  value: string
}

withDefaults(defineProps<{
  kbTitle?: string
  kbSub?: string
  repos: KnowledgeRepo[]
  kbStep?: number | string
  kgTitle?: string
  kgSub?: string
  graphs: KnowledgeGraphItem[]
  kgStep?: number | string
}>(), {
  kbTitle: '企业知识库',
  kbSub: '',
  kgTitle: '领域知识图谱',
  kgSub: '',
})
</script>

<template>
  <FiiStep class="fii-kg-zone kb" :step="kbStep" anim="fly-up">
    <div class="fii-kg-head">
      <b>{{ kbTitle }}</b>
      <span v-if="kbSub">{{ kbSub }}</span>
    </div>
    <div class="fii-kb-grid" :style="{ gridTemplateColumns: `repeat(${repos.length}, minmax(0, 1fr))` }">
      <div v-for="(r, i) in repos" :key="i" class="fii-kb-card">
        <h4>{{ r.title }}</h4>
        <p>{{ r.content }}</p>
        <span>{{ r.target }}</span>
      </div>
    </div>
  </FiiStep>

  <FiiStep class="fii-kg-zone kg" :step="kgStep" anim="fly-up">
    <div class="fii-kg-head">
      <b>{{ kgTitle }}</b>
      <span v-if="kgSub">{{ kgSub }}</span>
    </div>
    <div class="fii-graph-grid">
      <div v-for="(g, i) in graphs" :key="i" class="fii-graph-card">
        <div class="fii-gc-top">
          <b>{{ g.title }}</b>
          <span>{{ g.value }}</span>
        </div>
        <div class="fii-gc-chain">{{ g.chain }}</div>
      </div>
    </div>
  </FiiStep>
</template>
