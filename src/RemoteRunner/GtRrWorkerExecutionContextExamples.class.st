Class {
	#name : #GtRrWorkerExecutionContextExamples,
	#superclass : #Object,
	#category : #'RemoteRunner-Examples'
}

{ #category : #examples }
GtRrWorkerExecutionContextExamples >> stopWithoutProcesses [
	<gtExample>
	| context |
	context := GtRrWorkerExecutionContext new.
	self assert: (context instVarNamed: #timeoutProcess) isNil.
	self assert: (context instVarNamed: #executionProcess) isNil.
	context stop.
	^ context
]

{ #category : #examples }
GtRrWorkerExecutionContextExamples >> stopWithoutTimeoutProcess [
	<gtExample>
	| context |
	context := GtRrWorkerExecutionContext new.
	self assert: (context instVarNamed: #timeoutProcess) isNil.
	context stopTimeout.
	^ context
]
