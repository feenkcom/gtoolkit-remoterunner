Class {
	#name : #GtRrMqWorkerConnectionStrategyExamples,
	#superclass : #Object,
	#traits : 'TAssertable',
	#classTraits : 'TAssertable classTrait',
	#category : #'RemoteRunner-MQ'
}

{ #category : #examples }
GtRrMqWorkerConnectionStrategyExamples >> deliveryWhileSlotOccupiedFails [
	"A task delivered while another task still occupies the slot is an error, and leaves the slot unchanged."
	<gtExample>
	<return: #GtRrMqWorkerConnectionStrategy>
	| recorder strategy taskB |
	recorder := GtRrExamplesMqProcessorRecorder new.
	strategy := self strategyWith: recorder.
	taskB := self taskContextNamed: 'B'.
	strategy setNextTask: taskB ackFrame: #fB.
	self
		should: [strategy setNextTask: taskB ackFrame: #fB2]
		raise: Error
		withExceptionDo: 
			[:ex |
			self assert: (ex messageText includesSubstring: 'is still running')].
	self assert: strategy currentTaskContext identicalTo: taskB.
	self assert: recorder writes isEmpty.
	^strategy
]

{ #category : #examples }
GtRrMqWorkerConnectionStrategyExamples >> issueSequenceReplay [
	"Replay the failure sequence of feenkcom/gtoolkit#5333 on the connection strategy:
	1. Task A fails and is reported.
	2. Task B starts.
	3. A is reported a second time (the forked ifCurtailed: path) while B is running.
	4. Previously this acked B's frame, letting the MQ server deliver C while B was running.
	   Now B's frame is only acked when B finishes, so C is delivered afterwards.
	5. B finishes, C is taken from the slot (it used to be nil, quitting the worker) and runs.
	6. D is redelivered and rejected, acking its own frame.
	7. Every frame is written exactly once, in order, so no task is lost."
	<gtExample>
	<return: #GtRrExamplesMqProcessorRecorder>
	| recorder strategy taskA taskB taskC taskD logger |
	recorder := GtRrExamplesMqProcessorRecorder new.
	strategy := self strategyWith: recorder.
	taskA := self taskContextNamed: 'A'.
	taskB := self taskContextNamed: 'B'.
	taskC := self taskContextNamed: 'C'.
	taskD := self taskContextNamed: 'D'.
	logger := MemoryLogger new.
	logger runFor: GtRrMqStaleTaskReportSignal
		during: 
			["1."
			strategy setNextTask: taskA ackFrame: #fA.
			self assert: strategy nextTask identicalTo: taskA.
			strategy taskFailed: taskA with: (Error new messageText: 'A failed').
			"2."
			strategy setNextTask: taskB ackFrame: #fB.
			self assert: strategy nextTask identicalTo: taskB.
			"3."
			strategy taskFailed: taskA
				with: (Error new messageText: 'Task process terminated unexpectedly').
			"4."
			self assert: recorder writes asArray equals: #(#fA).
			self assert: strategy currentTaskContext identicalTo: taskB.
			"5."
			strategy taskDone: taskB with: #b.
			strategy setNextTask: taskC ackFrame: #fC.
			self assert: strategy nextTask identicalTo: taskC.
			strategy taskDone: taskC with: #c.
			"6."
			strategy rejectRedeliveredTask: taskD ackFrame: #fD].
	"7."
	self assert: recorder writes asArray equals: #(#fA #fB #fC #fD).
	self assert: strategy currentTaskContext isNil.
	self assert: logger recordings size equals: 1.
	self assert: logger recordings first taskContextId equals: 'A'.
	self
		assert: (recorder failedMessages collect: [:each | each taskContextId])
				asArray
		equals: #('A' 'A' 'D').
	self
		assert: ((recorder messages
				select: [:each | each class = GtRrWorkerTaskDoneMessage])
					collect: [:each | each taskContextId]) asArray
		equals: #('B' 'C').
	^recorder
]

{ #category : #examples }
GtRrMqWorkerConnectionStrategyExamples >> lateFailureReportDoesNotAckCurrentTask [
	"A late failure report of task A, received while task B is running, must not acknowledge B's frame.
	The duplicate report is still sent to the runner, which ignores it, and is logged as stale."
	<gtExample>
	<return: #GtRrExamplesMqProcessorRecorder>
	| recorder strategy taskA taskB logger |
	recorder := GtRrExamplesMqProcessorRecorder new.
	strategy := self strategyWith: recorder.
	taskA := self taskContextNamed: 'A'.
	taskB := self taskContextNamed: 'B'.
	logger := MemoryLogger new.
	logger runFor: GtRrMqStaleTaskReportSignal
		during: 
			[strategy setNextTask: taskA ackFrame: #fA.
			self assert: strategy nextTask identicalTo: taskA.
			strategy taskFailed: taskA with: (Error new messageText: 'A failed').
			strategy setNextTask: taskB ackFrame: #fB.
			self assert: strategy nextTask identicalTo: taskB.
			strategy taskFailed: taskA with: (Error new messageText: 'A failed again').
			self assert: recorder writes asArray equals: #(#fA).
			self assert: strategy currentTaskContext identicalTo: taskB.
			strategy taskDone: taskB with: #b].
	self assert: recorder writes asArray equals: #(#fA #fB).
	self assert: strategy currentTaskContext isNil.
	self assert: logger recordings size equals: 1.
	self assert: logger recordings first taskContextId equals: 'A'.
	self
		assert: (recorder failedMessages collect: [:each | each taskContextId])
				asArray
		equals: #('A' 'A').
	^recorder
]

{ #category : #examples }
GtRrMqWorkerConnectionStrategyExamples >> redeliveredTaskWhileRunning [
	"A redelivered task that arrives while another task is running is rejected with its own frame.
	The running task keeps its slot and frame."
	<gtExample>
	<return: #GtRrExamplesMqProcessorRecorder>
	| recorder strategy taskB taskD |
	recorder := GtRrExamplesMqProcessorRecorder new.
	strategy := self strategyWith: recorder.
	taskB := self taskContextNamed: 'B'.
	taskD := self taskContextNamed: 'D'.
	strategy setNextTask: taskB ackFrame: #fB.
	self assert: strategy nextTask identicalTo: taskB.
	strategy rejectRedeliveredTask: taskD ackFrame: #fD.
	self assert: recorder writes asArray equals: #(#fD).
	self
		assert: (recorder failedMessages collect: [:each | each taskContextId])
				asArray
		equals: #('D').
	self assert: strategy currentTaskContext identicalTo: taskB.
	strategy taskDone: taskB with: #b.
	self assert: recorder writes asArray equals: #(#fD #fB).
	self assert: strategy currentTaskContext isNil.
	^recorder
]

{ #category : #private }
GtRrMqWorkerConnectionStrategyExamples >> strategyWith: aGtRrExamplesMqProcessorRecorder [
	"Answer a connection strategy that sends to the supplied recorder instead of an MQ server"
	| worker strategy |
	strategy := GtRrMqWorkerConnectionStrategy new
				mqProcessor: aGtRrExamplesMqProcessorRecorder.
	worker := GtRrWorker new.
	worker attributes at: GtRrWorker stompMqQueueNames
		put: '/queue/a:/queue/b:/queue/c'.
	worker connectionStrategy: strategy.
	^strategy
]

{ #category : #private }
GtRrMqWorkerConnectionStrategyExamples >> taskContextNamed: aString [
	^(GtRrWorkerTaskContext new)
		taskContextId: aString;
		jobId: 'job';
		task: (GtRrExampleValueTask new value: aString);
		yourself
]
