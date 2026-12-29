
{} (:schema-version |1)
  :modules $ {}
    |Respo/alerts.calcit $ {} (:commit |e78d3eac0d7405ae3cd70bfa990cbc22367e91b7)
      :ref-kind :tag
      :reference |0.15.0
      :repository |Respo/alerts.calcit
      :dependencies $ {} (|Respo/respo-ui.calcit |0.17.0)
        |Respo/respo.calcit |0.21.0
        |calcit-lang/js-ffi |0.2.55
    |Respo/reel.calcit $ {} (:commit |513769986dcf539e99e1fe9294f3fff0686d16ab)
      :ref-kind :tag
      :reference |0.12.1
      :repository |Respo/reel.calcit
      :dependencies $ {} (|Respo/respo.calcit |0.21.1)
        |calcit-lang/js-ffi |0.2.55
    |Respo/respo-markdown.calcit $ {} (:commit |66943a3b1cdce61f40db3b17b5af2fb1dea8c2e7)
      :ref-kind :tag
      :reference |0.9.31
      :repository |Respo/respo-markdown.calcit
      :dependencies $ {} (|Respo/respo-ui.calcit |0.17.0)
        |Respo/respo.calcit |0.21.1
        |calcit-lang/js-ffi |0.2.55
    |Respo/respo-router.calcit $ {} (:commit |a3eba262b2710e5bfb54c9277950010fd5768478)
      :ref-kind :tag
      :reference |0.12.42
      :repository |Respo/respo-router.calcit
      :dependencies $ {} (|Respo/respo.calcit |0.21.0)
        |calcit-lang/js-ffi |0.2.55
    |Respo/respo-ui.calcit $ {} (:commit |9bdcae77f52388f1728899ca268139cfc8977ec4)
      :ref-kind :tag
      :reference |0.17.1
      :repository |Respo/respo-ui.calcit
      :dependencies $ {} (|Respo/respo-router.calcit |0.12.42)
        |Respo/respo.calcit |0.21.2
        |calcit-lang/js-ffi |0.2.55
    |Respo/respo.calcit $ {} (:commit |c1419f2d375890a7491c3bd191cb20eb16243fcf)
      :ref-kind :tag
      :reference |0.21.2
      :repository |Respo/respo.calcit
      :dependencies $ {} $ |calcit-lang/js-ffi |0.2.55
    |calcit-lang/docs-workflow $ {} (:commit |4c6b3189170e84ab9fa84fd078419d58ab543422)
      :ref-kind :tag
      :reference |0.2.0
      :repository |calcit-lang/docs-workflow
      :dependencies $ {} (|Respo/alerts.calcit |0.15.0)
        |Respo/reel.calcit |0.12.0
        |Respo/respo-markdown.calcit |0.9.30
        |Respo/respo-router.calcit |0.12.42
        |Respo/respo-ui.calcit |0.17.0
        |Respo/respo.calcit |0.21.0
        |calcit-lang/js-ffi |0.2.55
    |calcit-lang/js-ffi $ {} (:commit |7110f127b8963db5b91c31ff7cf9e1e96ef5dcc8)
      :ref-kind :tag
      :reference |0.2.58
      :repository |calcit-lang/js-ffi
      :dependencies $ {}
