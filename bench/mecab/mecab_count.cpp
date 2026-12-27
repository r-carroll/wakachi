// MeCab (C++) baseline for bench/throughput.rb: same corpus, same protocol
// (dictionary loaded once, 3 warmup passes, 5 timed passes, sentence by
// sentence, count best-path tokens, no output).
// Build: c++ -O2 -o mecab_count mecab_count.cpp $(mecab-config --cflags --libs)
// Run:   ./mecab_count DICDIR CORPUS
#include <mecab.h>
#include <sys/resource.h>
#include <algorithm>
#include <chrono>
#include <cstdio>
#include <fstream>
#include <string>
#include <vector>

int main(int argc, char **argv) {
  if (argc < 3) { std::fprintf(stderr, "usage: mecab_count DICDIR CORPUS\n"); return 1; }
  std::vector<std::string> sentences;
  std::ifstream in(argv[2]);
  for (std::string line; std::getline(in, line);) sentences.push_back(line);

  auto t0 = std::chrono::steady_clock::now();
  std::string arg = std::string("-d ") + argv[1];
  MeCab::Model *model = MeCab::createModel(arg.c_str());
  if (!model) { std::fprintf(stderr, "%s\n", MeCab::getLastError()); return 1; }
  MeCab::Tagger *tagger = model->createTagger();
  MeCab::Lattice *lattice = model->createLattice();
  double load_s = std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count();

  auto run = [&]() {
    long n = 0;
    for (const auto &s : sentences) {
      lattice->set_sentence(s.c_str());
      tagger->parse(lattice);
      for (const MeCab::Node *node = lattice->bos_node()->next; node && node->next; node = node->next) ++n;
    }
    return n;
  };
  for (int i = 0; i < 3; ++i) run();
  std::vector<double> times;
  long tokens = 0;
  for (int i = 0; i < 5; ++i) {
    auto t = std::chrono::steady_clock::now();
    tokens = run();
    times.push_back(std::chrono::duration<double>(std::chrono::steady_clock::now() - t).count());
  }
  std::vector<double> sorted = times;
  std::sort(sorted.begin(), sorted.end());
  // Peak RSS. ru_maxrss is kB on Linux (same as VmHWM) and bytes on macOS.
  struct rusage ru;
  getrusage(RUSAGE_SELF, &ru);
#ifdef __APPLE__
  long hwm_kb = ru.ru_maxrss / 1024;
#else
  long hwm_kb = ru.ru_maxrss;
#endif
  std::printf("{\n  \"vm_hwm_kb\": %ld,\n  \"mecab_version\": \"%s\",\n  \"model_load_s\": %.4f,\n  \"sentences\": %zu,\n  \"tokens\": %ld,\n  \"pass_s\": [%.4f, %.4f, %.4f, %.4f, %.4f],\n  \"median_s\": %.4f,\n  \"min_s\": %.4f\n}\n",
              hwm_kb, MeCab::Model::version(), load_s, sentences.size(), tokens,
              times[0], times[1], times[2], times[3], times[4], sorted[2], sorted[0]);
  delete lattice; delete tagger; delete model;
  return 0;
}
