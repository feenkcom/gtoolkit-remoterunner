"
Examples of how a GtRrRpcRequestMessage evaluates its request and sends the response, using a GtRrExamplesMqProcessorRecorder in place of an MQ processor.
"
Class {
	#name : #GtRrRpcRequestMessageExamples,
	#superclass : #Object,
	#traits : 'TAssertable',
	#classTraits : 'TAssertable classTrait',
	#category : #'RemoteRunner-MQ'
}

{ #category : #examples }
GtRrRpcRequestMessageExamples >> rpcRequestEvaluatesInItsOwnGroup [
	"An RPC request is evaluated by a future worker of the #GtRrRpcRequestProcessor group, not the image-wide Unspecified group, so that blocking RPCs, e.g. worker registrations waiting on the runner, can't starve other futures.
	The future runs in a process forked by the worker, which records the worker process as its #parentProcess.
	The result is sent back to the response queue after the evaluation returns, so wait briefly for it."

	<gtExample>
	<return: #GtRrRpcResponseMessage>
	| recorder evaluated request workerGroup remainingWaits response |
	recorder := GtRrExamplesMqProcessorRecorder new.
	evaluated := Semaphore new.
	request := GtRrRpcRequestMessage new
			rpcId: 'rpc-1';
			responseQueue: #responseQueue;
			evaluationMessage: (GtRrBlockClosureMessage new
					blockClosure: [ | workerProcess |
						workerProcess := AsyncProcessProperties
								process: Processor activeProcess
								property: #parentProcess
								ifAbsent: [ nil ].
						workerGroup := workerProcess
								ifNotNil: [ (AsyncProcessProperties reifiedProcess: workerProcess ifAbsent: [ nil ])
										ifNotNil: [ :aProcess | aProcess worker group ] ].
						evaluated signal.
						42 ]).
	request
		processMq: nil
		processor: recorder
		for: nil.

	self
		assert: (evaluated waitTimeoutSeconds: 5) not
		description: [ 'The RPC request was not evaluated in time' ].
	self assert: workerGroup equals: request asyncWorkerConfiguration group.
	self assert: workerGroup value equals: #GtRrRpcRequestProcessor.

	remainingWaits := 100.
	[ recorder messages isEmpty and: [ remainingWaits > 0 ] ]
		whileTrue: [ remainingWaits := remainingWaits - 1.
			(Delay forMilliseconds: 10) wait ].
	self assert: recorder messages size equals: 1.
	response := recorder messages first.
	self assert: response class equals: GtRrRpcResponseMessage.
	self assert: response rpcId equals: 'rpc-1'.
	self assert: response result equals: 42.
	^ response
]
